{{/*
Trino clusters.

trino.clusters holds one entry per cluster: a coordinator and its workers. The templates of this folder are rendered
once per entry, with the root context and the entry under .trinoCluster (name, spec):

  {{- range $name, $spec := include "peaka.trino.clusters" $ | fromYaml }}
  {{- with merge (dict "trinoCluster" (dict "name" $name "spec" ($spec | default dict))) $ }}

Nothing here names a cluster or counts them: one cluster is the same templates with one entry.
*/}}

{{/* trino.clusters; left empty, one cluster named default. */}}
{{- define "peaka.trino.clusters" -}}
{{- .Values.trino.clusters | default (dict "default" dict) | toYaml -}}
{{- end -}}

{{/* <release>-trino-<cluster>: the cluster's name, and the Service of its coordinator. */}}
{{- define "peaka.trino.cluster.fullname" -}}
{{- printf "%s-trino-%s" .Release.Name .trinoCluster.name | trunc 52 | trimSuffix "-" -}}
{{- end -}}

{{- define "peaka.trino.cluster.coordinator" -}}
{{- include "peaka.trino.cluster.fullname" . }}-coordinator
{{- end -}}

{{- define "peaka.trino.cluster.worker" -}}
{{- include "peaka.trino.cluster.fullname" . }}-worker
{{- end -}}

{{/* The cluster's worker count: its own, else trino.server.workers. */}}
{{- define "peaka.trino.cluster.workers" -}}
{{- if hasKey .trinoCluster.spec "workers" -}}
{{- int .trinoCluster.spec.workers -}}
{{- else -}}
{{- int .Values.trino.server.workers -}}
{{- end -}}
{{- end -}}

{{/* Labels every pod of the cluster carries; with component, what its Deployments select by. */}}
{{- define "peaka.trino.cluster.selectorLabels" -}}
app: {{ template "peaka.trino.fullname" . }}
release: {{ .Release.Name }}
trino-cluster: {{ .trinoCluster.name }}
{{- end -}}

{{- define "peaka.trino.image" -}}
{{ default (include "peaka.image.registry" .) .Values.trino.image.registry }}/{{ .Values.trino.image.name }}:{{ .Values.trino.image.tag }}
{{- end -}}

{{/*
node.environment of the cluster: the configured name and a digest of what its Trino runs with, the image and the
configuration files.

A coordinator only takes workers of its own environment. During a rolling update the old and the new generation run
side by side, so the digest keeps a new worker from joining the old coordinator and an old worker from joining the new
one, and it is what a worker's readiness probe compares (deployment-_worker.yaml). A change that leaves Trino as it
was, such as the number of workers, leaves the environment as it was.
*/}}
{{- define "peaka.trino.cluster.environment" -}}
{{- $files := printf "%s\n%s\n%s" (include "peaka.trino.image" .) (include "peaka.trino.coordinator.files" .) (include "peaka.trino.worker.files" .) -}}
{{- printf "%s_%s" .Values.trino.server.node.environment ($files | sha256sum | trunc 8) -}}
{{- end -}}

{{- define "peaka.trino.nodeProperties" -}}
node.properties: |
  node.environment={{ include "peaka.trino.cluster.environment" . }}
  node.data-dir={{ .Values.trino.server.node.dataDir }}
  plugin.dir={{ .Values.trino.server.node.pluginDir }}
{{- range $configValue := .Values.trino.additionalNodeProperties }}
  {{ $configValue }}
{{- end }}
{{- end -}}

{{/* Secret with the token a coordinator sends to data-rest to read its catalogs (secret-catalog-store.yaml). */}}
{{- define "peaka.trino.catalogStore.secretName" -}}
{{ template "peaka.trino.fullname" . }}-catalog-store
{{- end -}}

{{/*
The token itself: trino.catalogStore.token, else one derived from the PostgreSQL password. Derived, not random, so a
render without cluster access (Argo CD, helm template) gives Trino and data-rest the same value every time. Whoever
has the PostgreSQL password can already read what the token protects.
*/}}
{{- define "peaka.trino.catalogStore.token" -}}
{{- if .Values.trino.catalogStore.token -}}
{{- .Values.trino.catalogStore.token -}}
{{- else -}}
{{- printf "trino-catalog-store:%s:%s" .Release.Name (include "peaka.postgresql.password" .) | sha256sum -}}
{{- end -}}
{{- end -}}

{{- define "peaka.trino.catalogStore.tokenEnv" -}}
- name: TRINO_CATALOG_STORE_TOKEN
  valueFrom:
    secretKeyRef:
      name: {{ include "peaka.trino.catalogStore.secretName" . }}
      key: token
{{- end -}}

{{/* Every coordinator by its own address, for data-rest: catalog statements go to each of them. */}}
{{- define "peaka.trino.coordinatorJdbcUrls" -}}
{{- $urls := list -}}
{{- range $name, $spec := include "peaka.trino.clusters" $ | fromYaml -}}
{{- $service := include "peaka.trino.cluster.fullname" (dict "Release" $.Release "trinoCluster" (dict "name" $name)) -}}
{{- $urls = append $urls (printf "jdbc:trino://%s.%s.svc.cluster.local:%v/?user=trino" $service $.Release.Namespace $.Values.trino.service.port) -}}
{{- end -}}
{{- join "," $urls -}}
{{- end -}}

{{- define "peaka.trino.gateway.fullname" -}}
{{ template "peaka.trino.fullname" . }}-gateway
{{- end -}}

{{- define "peaka.validate.trinoClusters" -}}
{{- if and (gt (len .Values.trino.clusters) 1) (not .Values.trino.gateway.enabled) -}}
{{- fail "trino.clusters has more than one cluster: set trino.gateway.enabled, the services reach them through Trino Gateway." -}}
{{- end -}}
{{- range $name, $spec := include "peaka.trino.clusters" $ | fromYaml -}}
{{- if not (regexMatch "^[a-z0-9]([-a-z0-9]{0,18}[a-z0-9])?$" $name) -}}
{{- fail (printf "trino.clusters.%s: a cluster's name is up to 20 lowercase letters, digits and dashes." $name) -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{/* Trino Gateway's config.yaml: what the chart sets, then trino.gateway.config over it. */}}
{{- define "peaka.trino.gateway.config" -}}
{{- $timeout := .Values.trino.gateway.healthCheck.timeout -}}
{{- $config := dict
  "serverConfig" (dict
    "node.environment" .Values.trino.server.node.environment
    "http-server.http.port" (int .Values.trino.service.port)
    "monitor.http-client.connect-timeout" $timeout
    "monitor.http-client.request-timeout" $timeout
    "monitor.http-client.idle-timeout" $timeout)
  "dataStore" (dict
    "jdbcUrl" (printf "jdbc:postgresql://%s:%v/%s%s" (include "peaka.postgresql.host" .) (include "peaka.postgresql.port" .) .Values.trino.gateway.database (ternary "?ssl=true" "" (eq (include "peaka.postgresql.ssl" .) "true")))
    "user" (include "peaka.postgresql.user" .)
    "password" (include "peaka.postgresql.password" .)
    "driver" "org.postgresql.Driver")
  "clusterStatsConfiguration" (dict "monitorType" "INFO_API")
  "monitor" (dict "taskDelay" .Values.trino.gateway.healthCheck.interval) -}}
{{- mergeOverwrite $config (deepCopy .Values.trino.gateway.config) | toYaml -}}
{{- end -}}

{{/* The clusters as Trino Gateway holds them: name and the coordinator's address, one per line. */}}
{{- define "peaka.trino.gateway.backends" -}}
{{- $lines := list -}}
{{- range $name, $spec := include "peaka.trino.clusters" $ | fromYaml -}}
{{- $service := include "peaka.trino.cluster.fullname" (dict "Release" $.Release "trinoCluster" (dict "name" $name)) -}}
{{- $lines = append $lines (printf "%s http://%s.%s.svc.cluster.local:%v" $name $service $.Release.Namespace $.Values.trino.service.port) -}}
{{- end -}}
{{- join "\n" $lines -}}
{{- end -}}
