{{/*
Expand the name of the chart.
*/}}
{{- define "peaka.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Create a default fully qualified app name.
We truncate at 63 chars because some Kubernetes name fields are limited to this (by the DNS naming spec).
If release name contains chart name it will be used as a full name.
*/}}
{{- define "peaka.fullname" -}}
{{- if .Values.fullnameOverride }}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- $name := default .Chart.Name .Values.nameOverride }}
{{- if contains $name .Release.Name }}
{{- .Release.Name | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- end }}
{{- end }}

{{/*
Create chart name and version as used by the chart label.
*/}}
{{- define "peaka.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Common labels
*/}}
{{- define "peaka.labels" -}}
helm.sh/chart: {{ include "peaka.chart" . }}
{{ include "peaka.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/*
Selector labels
*/}}
{{- define "peaka.selectorLabels" -}}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
Create the name of the service account to use
*/}}
{{- define "peaka.serviceAccountName" -}}
{{- if .Values.serviceAccount.create }}
{{- default (include "peaka.fullname" .) .Values.serviceAccount.name }}
{{- else }}
{{- default "default" .Values.serviceAccount.name }}
{{- end }}
{{- end }}

{{/*
Return  the proper Storage Class
{{ include "peaka.common.storage.class" ( dict "persistence" .Values.path.to.the.persistence "global" $.Values.global) }}
*/}}
{{- define "peaka.common.storage.class" -}}

  {{- $storageClass := .persistence.storageClass -}}
  {{- if .global -}}
      {{- if .global.storageClass -}}
          {{- $storageClass = .global.storageClass -}}
      {{- end -}}
  {{- end -}}

  {{- if $storageClass -}}
    {{- if (eq "-" $storageClass) -}}
        {{- printf "storageClassName: \"\"" -}}
    {{- else }}
        {{- printf "storageClassName: %s" $storageClass -}}
    {{- end -}}
  {{- end -}}

{{- end -}}

{{/*
Return the proper nodeSelector
{{ include "peaka.common.nodeSelector" ( dict "nodeSelector" .Values.path.to.the.nodeSelector "global" $.Values.global) }}
*/}}
{{- define "peaka.common.nodeSelector" -}}
  {{- $nodeSelector := .nodeSelector -}}
  {{- if .global -}}
      {{- if .global.nodeSelector -}}
          {{- $nodeSelector = .global.nodeSelector -}}
      {{- end -}}
  {{- end -}}
  {{- if $nodeSelector -}}
nodeSelector:
{{ toYaml $nodeSelector | indent 2 -}}
  {{- end -}}
{{- end -}}

{{/*
Return the proper tolerations
{{ include "peaka.common.tolerations" ( dict "tolerations" .Values.path.to.the.tolerations "global" $.Values.global) }}
*/}}
{{- define "peaka.common.tolerations" -}}
  {{- $tolerations := .tolerations -}}
  {{- if .global -}}
      {{- if .global.tolerations -}}
          {{- $tolerations = .global.tolerations -}}
      {{- end -}}
  {{- end -}}
  {{- if $tolerations -}}
tolerations:
{{ toYaml $tolerations | indent 2 -}}
  {{- end -}}
{{- end -}}

{{/*
Environment variables injected into Peaka services
*/}}
{{- define "peaka.common.envVars" -}}
MINIO_ADDRESS: {{ include "peaka.objectStore.endpoint" . | quote }}
MINIO_ACCESS_KEY: {{ include "peaka.objectStore.accessKey" . | quote }}
MINIO_SECRET_KEY: {{ include "peaka.objectStore.secretKey" .  | quote }}
MINIO_REGION: {{ include "peaka.objectStore.region" . | quote }}

{{- if .Values.externalObjectStore.enabled }}
S3_SINGLE_BUCKET_MODE: {{ .Values.externalObjectStore.singleBucketMode | default "false" | quote }}
S3_BUCKET_NAME: {{ .Values.externalObjectStore.bucket | quote }}
EXPORT_PUBLIC_MINIO_URL: {{ .Values.externalObjectStore.publicUrl | default (include "peaka.objectStore.endpoint" .) | quote }}
{{- else }}
EXPORT_PUBLIC_MINIO_URL: {{ printf "%s%s" (include "peaka.routes.baseUrl" .) (include "peaka.routes.exportPublicPath" .) | quote }}
{{- end }}

STUDIO_DB_ADDRESS: jdbc:postgresql://{{ include "peaka.postgresql.host" . }}:{{ include "peaka.postgresql.port" . }}/{{ include "peaka.postgresql.database" . }}
DB_HOST: {{ include "peaka.postgresql.host" . }}
DB_USERNAME: {{ include "peaka.postgresql.user" . }}
DB_PASSWORD: {{ include "peaka.postgresql.password" . }}
DB_PORT: {{ include "peaka.postgresql.port" . | quote }}
DB_NAME: {{ include "peaka.postgresql.database" . }}
DB_SSL: {{ include "peaka.postgresql.ssl" . | quote }}

EXPORT_DOWNLOAD_PROXY_ENABLED: {{ .Values.exportDownloadProxy.enabled | default false | quote }}

SECRET_STORAGE_SERVICE: http://{{ include "peaka.fullname" . }}-be-secret-store-service.{{ .Release.Namespace }}.svc.cluster.local:80

AUTH_SERVICE_EXTERNAL_ADDRESS: {{ include "peaka.routes.baseServiceUrl" . }}/auth
DISPATCHER_HOST_NAME: {{ include "peaka.routes.baseServiceUrlNoScheme" . }}/dispatcher
API_HOST_NAME_PATTERN: "{{ include "peaka.routes.baseUrlNoScheme" . }}/{{ include "peaka.routes.apiPath" . }}/.*"
STUDIO_HOST: {{ include "peaka.routes.baseUrl" . }}
STUDIO_API_HOST: {{ include "peaka.routes.baseServiceUrl" . }}/studioapi
CODE2_DOMAIN: {{ .Values.accessUrl.domain }}
DISPATCHER_URL: {{ include "peaka.routes.baseServiceUrl" . }}/dispatcher
COLLABORATION_BACKEND_ADDRESS: {{ include "peaka.websocketScheme" . }}://{{ include "peaka.routes.baseServiceUrlNoScheme" . }}/sharedb
STUDIO_API_URL: {{ include "peaka.routes.baseServiceUrl" . }}/studioapi/api
TOKEN_SERVICE_PUBLIC_URL: {{ include "peaka.routes.baseServiceUrl" . }}/token-service
TOKEN_SERVICE_REDIRECT_URL: {{ include "peaka.routes.baseUrl" . }}/oauth2/callback
DBC_PUBLIC_URL: {{ include "peaka.dbc.url" . }}
STUDIO_API_HOST_NO_SCHEME: {{ .Values.accessUrl.domain }}

{{/* MCP server + OAuth2 authorization server. Single-host install: the OAuth
endpoints are served from the access URL root (so the issuer is the access URL
itself) and the MCP resource lives under /mcp — routing is in
ingresses/mcp-server-ingress-route.yaml. */}}
OAUTH_AUTHORIZATION_SERVER_URL: {{ include "peaka.routes.baseUrl" . }}
OAUTH2_ISSUER_URL: {{ include "peaka.routes.baseUrl" . }}
OAUTH_ISSUER: {{ include "peaka.routes.baseUrl" . }}
OAUTH_JWKS_URI: {{ include "peaka.routes.baseUrl" . }}/oauth2/jwks
OAUTH_RESOURCE: {{ include "peaka.routes.baseUrl" . }}
MCP_RESOURCE_URL: {{ include "peaka.routes.baseUrl" . }}/mcp
OAUTH_REQUIRED_SCOPE: user_access
{{/* Without this the MCP server falls back to its compiled-in cloud default
(https://partner.peaka.studio/api/v1), which is unreachable from on-prem
installs. Single-host layout: the partner API is the cloud-gateway behind
the /partner path prefix. */}}
PARTNER_API_BASE_URL: {{ include "peaka.routes.baseUrl" . }}/{{ include "peaka.routes.partnerPath" . }}/api/v1

ENVIRONMENT: production
TEST_ENVIRONMENT: "false"
CLUSTER_NAMESPACE: prod

ZONE: onprem

LOGIN_BETA_CLOSED: "false"
ENVIRONMENT_SCOPE: STABLE
USER_ACTIVATION: DEFAULT_ACTIVE
ENABLE_TABLE_ACTIVE: "true"
HUBSPOT_ENABLED: "false"

{{ if .Values.externalRedis.enabled -}}
REDIS_MODE: {{ .Values.externalRedis.mode | quote }}
REDIS_TLS_ENABLED: {{ .Values.externalRedis.tls.enabled | quote }}
{{- if eq .Values.externalRedis.mode "sentinel" }}
REDIS_SENTINEL_ADDRESSES: {{ join "," .Values.externalRedis.sentinel.addresses | quote }}
REDIS_SENTINEL_MASTER_NAME: {{ .Values.externalRedis.sentinel.masterName | quote }}
{{- /* Some services do not start when this variable is missing; its value is not used with Sentinel. */}}
REDIS_SINGLE_SERVER_HOST_NAME: ""
{{- else }}
REDIS_SINGLE_SERVER_ADDRESS: redis://{{ .Values.externalRedis.host }}:{{ .Values.externalRedis.port }}
REDIS_SINGLE_SERVER_HOST_NAME: {{ .Values.externalRedis.host }}
REDIS_PORT: {{ .Values.externalRedis.port | quote }}
{{- end }}
{{- else -}}
REDIS_SINGLE_SERVER_ADDRESS: redis://{{ include "peaka.redis-master.fullname" . }}.{{ .Release.Namespace }}.svc.cluster.local:6379
REDIS_SINGLE_SERVER_HOST_NAME: {{ include "peaka.redis-master.fullname" . }}.{{ .Release.Namespace }}.svc.cluster.local
{{- end }}

{{ if .Values.externalKafka.enabled -}}
BOOTSTRAP_ADDRESS: {{ join "," .Values.externalKafka.bootstrapServers | quote }}
KAFKA_SECURITY_PROTOCOL: {{ .Values.externalKafka.securityProtocol | quote }}
{{- if eq (include "peaka.kafka.sasl.enabled" .) "true" }}
KAFKA_SASL_MECHANISM: {{ .Values.externalKafka.sasl.mechanism | quote }}
{{- end }}
{{- if eq (include "peaka.kafka.clientCert.enabled" .) "true" }}
KAFKA_SSL_CLIENT_CERT_PATH: /secrets/kafka-client/tls.crt
KAFKA_SSL_CLIENT_KEY_PATH: /secrets/kafka-client/tls.key
{{- end }}
{{- else -}}
BOOTSTRAP_ADDRESS: {{ include "peaka.kafka.fullname" . }}.{{ .Release.Namespace }}.svc.cluster.local:{{ include "peaka.kafka.port" . }}
{{- end }}
KAFKA_CONNECT_ADDRESS: http://{{ include "peaka.kafka-connect.fullname" . }}.{{ .Release.Namespace }}.svc.cluster.local:8083
KAFKA_CONNECT_CLUSTER_NAME: {{ include "peaka.kafka-connect.fullname" . }}
PEAKA_KAFKA_CONNECT_ADDRESS: "http://{{ include "peaka.monitoring-kafka-connect.fullname" . }}.{{ .Release.Namespace }}.svc.cluster.local:{{ .Values.monitoringKafkaConnect.servicePort }}"

{{- if .Values.temporal.enabled }}
TEMPORAL_ENABLED: "true"
TEMPORAL_TARGET: {{ include "peaka.temporal.fullname" . }}-frontend.{{ .Release.Namespace }}.svc.cluster.local:{{ include "peaka.temporal.frontend.grpcPort" . }}
{{- else }}
TEMPORAL_ENABLED: "false"
{{- end }}

STUDIODB_SCHEMA: studio

TRINO_ADDRESS: jdbc:trino://{{ include "peaka.trino.fullname" . }}.{{ .Release.Namespace }}.svc.cluster.local:8080
TRINO_JDBC_URL: jdbc:trino://{{ include "peaka.trino.fullname" . }}.{{ .Release.Namespace }}.svc.cluster.local:8080/?user=trino
{{- if .Values.trino.accessControl }}
TRINO_ACCESS_CONTROL_ENABLED: "true"
{{- else }}
TRINO_ACCESS_CONTROL_ENABLED: "false"
{{- end }}

HIVE_CONFIG_FOLDER: {{ default "/etc/trino/hive_config" .Values.trino.server.hiveConfigPath }}

TOKEN_SERVICE_INTERNAL_ADDRESS: http://{{ include "peaka.fullname" . }}-be-token-service.{{ .Release.Namespace }}.svc.cluster.local:80
AUTH_SERVICE_INTERNAL_ADDRESS: http://{{ include "peaka.fullname" . }}-be-auth-service.{{ .Release.Namespace }}.svc.cluster.local:80
DATA_REST_INTERNAL_ADDRESS: http://{{ include "peaka.fullname" . }}-be-data-rest.{{ .Release.Namespace }}.svc.cluster.local:80
EMAIL_SERVICE_INTERNAL_URL: http://{{ include "peaka.fullname" . }}-be-email-service.{{ .Release.Namespace }}.svc.cluster.local:80
PERMISSIONS_SERVICE_ADDRESS: http://{{ include "peaka.fullname" . }}-be-permission-service.{{ .Release.Namespace }}.svc.cluster.local:80
STUDIO_API_SERVICE_ADDRESS: http://{{ include "peaka.fullname" . }}-be-studio-api.{{ .Release.Namespace }}.svc.cluster.local:80
METADATA_SERVICE_URL: http://{{ include "peaka.fullname" . }}-be-metadata-service.{{ .Release.Namespace }}.svc.cluster.local:80
METADATA_SERVICE_HOST: {{ include "peaka.fullname" . }}-be-metadata-service.{{ .Release.Namespace }}.svc.cluster.local
STUDIO_API_SERVICE_HOST_NAME: {{ include "peaka.fullname" . }}-be-studio-api.{{ .Release.Namespace }}.svc.cluster.local
SHAREDB_URL: http://{{ include "peaka.fullname" . }}-be-collab-sharedb-http.{{ .Release.Namespace }}.svc.cluster.local:80
SCHEDULEDFLOWRUNNER_URL: http://{{ include "peaka.fullname" . }}-be-scheduled-flow-runner.{{ .Release.Namespace }}.svc.cluster.local:80
ACTION_SERVICE_URL: http://{{ include "peaka.fullname" . }}-be-workflow-worker-express.{{ .Release.Namespace }}.svc.cluster.local:80/express-worker/action/execute
DATA_CACHE_SERVICE_URL: http://{{ include "peaka.fullname" . }}-be-data-cache.{{ .Release.Namespace }}.svc.cluster.local:80
MONITORING_SERVICE_INTERNAL_URL: http://{{ include "peaka.fullname" . }}-be-monitoring-service.{{ .Release.Namespace }}.svc.cluster.local:80
EXPRESS_WORKFLOW_WORKER_BASE_URL: http://{{ include "peaka.fullname" . }}-be-workflow-worker-express.{{ .Release.Namespace }}.svc.cluster.local:80
SEARCH_SERVICE_URL: http://{{ include "peaka.fullname" . }}-be-search-service.{{ .Release.Namespace }}.svc.cluster.local:80
SQL_SERVICE_URL: http://{{ include "peaka.fullname" . }}-be-sql-service.{{ .Release.Namespace }}.svc.cluster.local:80

JEXL_ADDRESS: localhost:8080
SIDECAR_PORT: "8080"


CODE2_DEFAULT_SENDER: "info@peaka.com"
CODE2_DEFAULT_EMAIL_SERVICE_PROVIDER: {{ default "sendgrid" .Values.emailServiceProvider }}
DEFAULT_SMTP_SERVER_HOST: {{ default "localhost" .Values.smtpServerHost }}
DEFAULT_SMTP_SERVER_PORT: {{ default "25" .Values.smtpServerPort | quote }}
DEFAULT_SMTP_SERVER_USERNAME: {{ default "default" .Values.smtpServerUsername }}
DEFAULT_SMTP_SERVER_PASSWORD: {{ default "default" .Values.smtpServerPassword }}
DEFAULT_SMTP_TLS_ENABLED: {{ default false .Values.smtpTlsEnabled | quote }}

JWT_RSA_PRIVATE_KEY_PATH: /secrets/jwt/rsa/privatekey.pem
JWT_RSA_PUBLIC_KEY_PATH: /secrets/jwt/rsa/publickey.pem
PUBLIC_CERT: /secrets/jwt/rsa/publickey.pem

SHAREDB_MONGO: {{ include "peaka.mongodb.url" . }}
{{- $sharedbLayout := default "database-per-app" .Values.collabSharedb.mongoLayout }}
{{- if not (has $sharedbLayout (list "database-per-app" "shared-database")) }}
{{- fail (printf "collabSharedb.mongoLayout is %q; it is database-per-app or shared-database." $sharedbLayout) }}
{{- end }}
SHAREDB_MONGO_LAYOUT: {{ $sharedbLayout | quote }}

APP_BASEDIR: /metadata
GITHUB_ENABLED: "false"
CONNECTOR_BASEDIR: /run/resource/connector

MATERIALIZED_VIEW_QUERY_TIMEOUT: {{ default 7200   .Values.dataCache.materializedViewQueryTimeout | quote }}

SAMPLE_DATA_APP_ID: {{ default "" .Values.sampleDataAppId | quote }}

BIGTABLE_BUFFER_DB_HOST: {{ include "peaka.postgresql.host" . }}
BIGTABLE_BUFFER_DB_PORT: {{ include "peaka.postgresql.port" . | quote }}
BIGTABLE_BUFFER_DB_USERNAME: {{ include "peaka.postgresql.user" . }}
BIGTABLE_BUFFER_DB_PASSWORD: {{ include "peaka.postgresql.password" . }}
BIGTABLE_BUFFER_DB_NAME: {{ include "peaka.bigtable.database" .  }}

PGVECTOR_DB_HOST: {{ include "peaka.postgresql.host" . }}
PGVECTOR_DB_NAME: {{ include "peaka.postgresql.database" . }}
PGVECTOR_DB_USER: {{ include "peaka.postgresql.user" . }}
PGVECTOR_DB_PASSWORD: {{ include "peaka.postgresql.password" . }}
PGVECTOR_DB_PORT: {{ include "peaka.postgresql.port" . | quote }}
PGVECTOR_DB_SCHEMA: "pgvector"

PAYMENT_ENABLED: "false"
USAGE_MONITORING_ENABLED: "true"
SOCIAL_LOGIN_ENABLED: "false"
CODE2_ENVIRONMENT: prod

DBC_PUBLIC_PORT: {{ include "peaka.dbc.port" . | quote }}
DBC_SCHEME: {{ include "peaka.httpScheme" . | quote }}
ONPREMISE: "true"

STUDIO_API_PORT: {{ .Values.accessUrl.port | quote }}
STUDIO_API_SCHEME: {{ include "peaka.httpScheme" . | quote }}
STUDIO_API_PATH: /service/studioapi/data

ZIPY_ENABLED: "false"
GA_ENABLED: "false"
POSTHOG_ENABLED: "false"
MIXPANEL_ENABLED: "false"
OPENAI_API_KEY: {{ default "" .Values.openAIApiKey | quote }}
CODE2_PUBLISHED_APPS_DOMAIN: {{  .Values.accessUrl.domain | quote }}
CODE2_PREVIEWED_APPS_DOMAIN: {{  .Values.accessUrl.domain | quote }}

GRPC_DNS_RESOLVER: native
PARTNER_API_ENABLED: {{ .Values.partnerApiEnabled | default false | quote }}
PROJECT_ACCESS_GATE_ENABLED: {{ .Values.accessControl.projectAccessGate.enabled | quote }}
PROJECT_ACCESS_GATE_SHADOW: {{ .Values.accessControl.projectAccessGate.shadow | quote }}
CUSTOM_ROLES_ENFORCEMENT_ENABLED: {{ .Values.accessControl.customRolesEnforcement.enabled | quote }}
CUSTOM_ROLES_ENFORCEMENT_SHADOW: {{ .Values.accessControl.customRolesEnforcement.shadow | quote }}
PROJECT_ACCESS_GUARD_ENABLED: {{ .Values.accessControl.projectAccessGuard.enabled | quote }}
PROJECT_ACCESS_GUARD_SHADOW: {{ .Values.accessControl.projectAccessGuard.shadow | quote }}
METADATA_REFRESH_CRON_ENABLED: {{ .Values.metadataRefreshCronEnabled | quote }}
SEMANTIC_MODEL_ENABLED: {{ .Values.semanticModelEnabled | quote }}
SEMANTIC_DISCOVERY_ENABLED: {{ .Values.semanticDiscoveryEnabled | quote }}
DATAPLEX_ENABLED: {{ .Values.dataplexEnabled | quote }}
PEAKA_PROBLEM_DEBUG: "false"

PERMIFY_URL: http://{{ include "peaka.permify.fullname" . }}.{{ .Release.Namespace }}.svc.cluster.local:{{ .Values.permify.app.server.http.port }}

MANAGEMENT_ENDPOINT_HEALTH_VALIDATE_GROUP_MEMBERSHIP: "false"

{{- /* JAVA_TOOL_OPTIONS: the custom-CA truststore (when Java services have one) and global.extraJavaToolOptions. */}}
{{- $javaOpts := list }}
{{- if eq (include "peaka.customCA.javaEnabled" .) "true" }}
{{- $javaOpts = append $javaOpts (printf "-Djavax.net.ssl.trustStore=/truststore/cacerts -Djavax.net.ssl.trustStorePassword=%s" (include "peaka.customCA.javaTruststorePassword" .)) }}
{{- end }}
{{- with .Values.global.extraJavaToolOptions }}
{{- $javaOpts = append $javaOpts . }}
{{- end }}
{{- if $javaOpts }}
JAVA_TOOL_OPTIONS: {{ join " " $javaOpts | quote }}
{{- end }}
{{- if eq (include "peaka.customCA.enabled" .) "true" }}
NODE_EXTRA_CA_CERTS: /custom-ca-bundle/ca-bundle.crt
{{- end }}
{{- end -}}

{{/*
JAVA_TOOL_OPTIONS entry for Java workloads that do not read the shared env ConfigMap (hive metastore, Kafka Connect).
Renders nothing unless global.extraJavaToolOptions is set.
*/}}
{{- define "peaka.extraJavaToolOptions.env" -}}
{{- with .Values.global.extraJavaToolOptions }}
- name: JAVA_TOOL_OPTIONS
  value: {{ . | quote }}
{{- end }}
{{- end -}}

{{/*
Set image registry for peaka images
*/}}
{{- define "peaka.image.registry" -}}
{{ .Values.imageRegistry | default "europe-west3-docker.pkg.dev/code2-324814/peaka-service-container-images" }}
{{- end -}}

{{/*
Resolve a container image reference from a single "image" value that may or
may not already include a registry host. If the first path segment looks like
a registry host (contains "." or ":", or is "localhost" — Docker's own
heuristic), the value is used as-is; otherwise the component registry override
(or the global default) is prepended.
Usage: include "peaka.image.resolve" (dict "root" . "image" <image> "registry" <componentRegistryOverride> "tag" <tag>)
*/}}
{{- define "peaka.image.resolve" -}}
{{- $tag := toString .tag -}}
{{- $firstSegment := first (splitList "/" .image) -}}
{{- if and (contains "/" .image) (or (contains "." $firstSegment) (contains ":" $firstSegment) (eq $firstSegment "localhost")) -}}
{{- printf "%s:%s" .image $tag -}}
{{- else -}}
{{- printf "%s/%s:%s" (default (include "peaka.image.registry" .root) .registry) .image $tag -}}
{{- end -}}
{{- end -}}

{{/*
Create imagePullSecret to pull Peaka images
*/}}
{{- define "peaka.imageRegistry.secret" -}}
{{- $registry := "https://europe-west3-docker.pkg.dev" -}}
{{- $username := "_json_key" -}}
{{- $email := "not@val.id" -}}
{{- $password := .Values.peakaContainerRegistryAccessSecret.gcpRegistryAuth.password -}}
{{- $auth := printf "%s:%s" $username $password | b64enc -}}
{{- $config := dict "auths" (dict $registry (dict "username" $username "password" $password "email" $email "auth" $auth)) -}}
{{- $config | toJson | b64enc -}}
{{- end -}}

{{/*
Create imagePullSecret for registry.redhat.io (terms-based registry service account)
*/}}
{{- define "peaka.redhatRegistry.secret" -}}
{{- $registry := "registry.redhat.io" -}}
{{- $username := .Values.redhatRegistryAccessSecret.auth.username -}}
{{- $email := "not@val.id" -}}
{{- $password := .Values.redhatRegistryAccessSecret.auth.password -}}
{{- $auth := printf "%s:%s" $username $password | b64enc -}}
{{- $config := dict "auths" (dict $registry (dict "username" $username "password" $password "email" $email "auth" $auth)) -}}
{{- $config | toJson | b64enc -}}
{{- end -}}

{{/*
Set http scheme for Peaka
*/}}
{{- define "peaka.httpScheme" -}}
{{- .Values.accessUrl.scheme -}}
{{- end }}

{{/*
Set ws scheme for Peaka
*/}}
{{- define "peaka.websocketScheme" -}}
{{- if eq .Values.accessUrl.scheme "http"  -}}
{{- "ws" }}
{{- else }}
{{- "wss" }}
{{- end }}
{{- end }}

{{/*
In-router TLS termination (traefikTls). The old top-level `tls` block is still
honoured for backward compatibility: the helpers below read traefikTls first
and fall back to tls, so existing values files keep working while only the new
name is documented and exposed in the form.
*/}}
{{- define "peaka.traefikTls.enabled" -}}
{{- if or (dig "enabled" false (.Values.traefikTls | default dict)) (dig "enabled" false (.Values.tls | default dict)) -}}true{{- end -}}
{{- end }}

{{- define "peaka.traefikTls.secretName" -}}
{{- default (dig "secretName" "" (.Values.tls | default dict)) (dig "secretName" "" (.Values.traefikTls | default dict)) -}}
{{- end }}

{{- define "peaka.traefikTls.cert" -}}
{{- default (dig "cert" "" (.Values.tls | default dict)) (dig "cert" "" (.Values.traefikTls | default dict)) -}}
{{- end }}

{{- define "peaka.traefikTls.key" -}}
{{- default (dig "key" "" (.Values.tls | default dict)) (dig "key" "" (.Values.traefikTls | default dict)) -}}
{{- end }}

{{/*
Set Ingress route entry point based on in-router TLS termination
*/}}
{{- define "peaka.ingress.entryPoint" -}}
{{- if (include "peaka.traefikTls.enabled" .) -}}
{{- "websecure" }}
{{- else }}
{{- "web" }}
{{- end }}
{{- end }}

{{/*
Set the Traefik service port the Ingress backend targets, based on in-router TLS.
When Traefik terminates TLS itself, the Ingress (e.g. a passthrough OpenShift
Route) must target the websecure port; otherwise web (HTTP).
*/}}
{{- define "peaka.ingress.servicePort" -}}
{{- if (include "peaka.traefikTls.enabled" .) -}}
{{- .Values.traefik.ports.websecure.exposedPort }}
{{- else }}
{{- .Values.traefik.ports.web.exposedPort }}
{{- end }}
{{- end }}

{{/*
Default Ingress path / pathType when derived from accessUrl. With in-router TLS
the Ingress is meant to become a passthrough OpenShift Route, which requires an
empty path and ImplementationSpecific pathType; otherwise a normal "/" Prefix.
*/}}
{{- define "peaka.ingress.path" -}}
{{- if (include "peaka.traefikTls.enabled" .) -}}{{- "" -}}{{- else -}}/{{- end -}}
{{- end }}
{{- define "peaka.ingress.pathType" -}}
{{- if (include "peaka.traefikTls.enabled" .) -}}ImplementationSpecific{{- else -}}Prefix{{- end -}}
{{- end }}


{{/* The scheme's default port must stay out of these URLs: OAUTH2_ISSUER_URL is
built from baseUrl, and RFC 8414 clients derive the metadata URL from the issuer
identifier WITHOUT the default port, then require the metadata's issuer to match
it byte for byte — an explicit :443 breaks every MCP/OAuth client. */}}
{{- define "peaka.routes.effectivePort" -}}
{{- $scheme := include "peaka.httpScheme" . -}}
{{- $port := .Values.accessUrl.port | toString -}}
{{- if or (not .Values.accessUrl.port) (and (eq $scheme "https") (eq $port "443")) (and (eq $scheme "http") (eq $port "80")) -}}
{{- else -}}
{{ $port }}
{{- end -}}
{{- end -}}

{{- define "peaka.routes.baseUrl" -}}
{{- $port := include "peaka.routes.effectivePort" . -}}
{{- if $port -}}
{{ include "peaka.httpScheme" . }}://{{ .Values.accessUrl.domain }}:{{ $port }}
{{- else -}}
{{ include "peaka.httpScheme" . }}://{{ .Values.accessUrl.domain }}
{{- end -}}
{{- end -}}


{{- define "peaka.routes.baseUrlNoScheme" -}}
{{- $port := include "peaka.routes.effectivePort" . -}}
{{- if $port -}}
{{ .Values.accessUrl.domain }}:{{ $port }}
{{- else -}}
{{ .Values.accessUrl.domain }}
{{- end -}}
{{- end -}}


{{- define "peaka.routes.baseServiceUrl" -}}
{{ include  "peaka.routes.baseUrl" . }}/{{ include "peaka.routes.servicePath" . }}
{{- end -}}

{{- define "peaka.routes.baseServiceUrlNoScheme" -}}
{{ include  "peaka.routes.baseUrlNoScheme" . }}/{{ include "peaka.routes.servicePath" . }}
{{- end -}}


{{- define "peaka.routes.servicePath" -}}
service
{{- end -}}

{{/*
Public sub-path under which the internal MinIO is exposed for query export
downloads. Lives under the service path (reserved for backend routes) to avoid
colliding with front-end paths. The reverse proxy strips this prefix before
reaching MinIO; be-data-rest grafts it onto presigned URLs.
*/}}
{{- define "peaka.routes.exportPublicPath" -}}
/{{ include "peaka.routes.servicePath" . }}/bucket
{{- end -}}

{{- define "peaka.routes.apiPath" -}}
api
{{- end -}}

{{- define "peaka.routes.partnerPath" -}}
partner
{{- end -}}

{{/* Secret that holds publickey.pem and privatekey.pem for signing and verifying JWTs. */}}
{{- define "peaka.jwt.secretName" -}}
{{- default (printf "%s-jwt-rsa-secret" (include "peaka.fullname" .)) .Values.jwt.existingSecret -}}
{{- end -}}

{{/* Changes with the key pair from values, so the services that read it restart; empty with jwt.existingSecret. */}}
{{- define "peaka.jwt.checksum" -}}
{{- if not .Values.jwt.existingSecret -}}
{{- printf "%s\n%s" .Values.jwt.privateKey .Values.jwt.publicKey | sha256sum -}}
{{- end -}}
{{- end -}}

{{/* Secret with the keys studio-api and data-rest sign and hash with. */}}
{{- define "peaka.serviceKeys.secretName" -}}
{{- default (printf "%s-service-keys" (include "peaka.fullname" .)) .Values.serviceKeys.existingSecret -}}
{{- end -}}

{{/* One of those keys as env. Only the service that uses a key gets it. Call with (dict "root" $ "key" "<name>"). */}}
{{- define "peaka.serviceKeys.env" -}}
- name: {{ .key }}
  valueFrom:
    secretKeyRef:
      name: {{ include "peaka.serviceKeys.secretName" .root }}
      key: {{ .key }}
{{- end -}}

{{/* Changes with the keys from values, so the two services restart; empty while the chart makes them. */}}
{{- define "peaka.serviceKeys.checksum" -}}
{{- with .Values.serviceKeys -}}
{{- if and (not .existingSecret) (or .governanceRandomHashKey .preparedStatementSigningKey) -}}
{{- printf "%s\n%s" .governanceRandomHashKey .preparedStatementSigningKey | sha256sum -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{/*
Secret-store encryption key. It lives in a Secret, not in the shared env ConfigMap: only secret-store reads it,
through a secretKeyRef. The Secret is secretStoreService.existingSecret, else the one the chart renders from
secretStoreService.secretEncryptionKey.
*/}}
{{- define "peaka.secretStore.keySecretName" -}}
{{- default (printf "%s-secret-store-key" (include "peaka.fullname" .)) .Values.secretStoreService.existingSecret -}}
{{- end -}}

{{/*
Key env of secret-store and its re-encryption Job. SECRET_STORE_SECRET_KEY (legacy) and SECRET_STORE_KEYS (v2 key
ring) are optional in the Secret, so an existingSecret may hold either or both; the service refuses to start when
it has nothing to write with.
*/}}
{{- define "peaka.secretStore.keyEnv" -}}
- name: SECRET_STORE_SECRET_KEY
  valueFrom:
    secretKeyRef:
      name: {{ include "peaka.secretStore.keySecretName" . }}
      key: SECRET_STORE_SECRET_KEY
      optional: true
- name: SECRET_STORE_KEYS
  valueFrom:
    secretKeyRef:
      name: {{ include "peaka.secretStore.keySecretName" . }}
      key: SECRET_STORE_KEYS
      optional: true
{{- with .Values.secretStoreService.activeEncryptionKey }}
- name: SECRET_STORE_ACTIVE_KEY
  value: {{ . | quote }}
{{- end }}
{{- end -}}

{{/*
The key earlier chart versions set by default. It is public. Only installs that already store data under it use it,
through secretStoreService.useFormerDefaultKey.
*/}}
{{- define "peaka.secretStore.formerDefaultKey" -}}
XXjAe6xLfVWTG5Rf
{{- end -}}

{{/*
The legacy key this install runs with now: from the env ConfigMap (chart versions up to 1.1.0-beta.35), else from the
key Secret of this chart. Empty on a new install, and whenever Helm renders without the cluster (helm template).
*/}}
{{- define "peaka.secretStore.liveLegacyKey" -}}
{{- $configMap := lookup "v1" "ConfigMap" .Release.Namespace (printf "%s-env-config" (include "peaka.fullname" .)) | default dict -}}
{{- $secret := lookup "v1" "Secret" .Release.Namespace (printf "%s-secret-store-key" (include "peaka.fullname" .)) | default dict -}}
{{- default (dig "data" "SECRET_STORE_SECRET_KEY" "" $secret | b64dec) (dig "data" "SECRET_STORE_SECRET_KEY" "" $configMap) -}}
{{- end -}}

{{/*
The legacy key to deploy: the one in values, else the one the install runs with, else the former default if values ask
for it. It stays in the Secret until dropLegacyKey, because stored values need it until they are re-encrypted.
*/}}
{{- define "peaka.secretStore.legacyKey" -}}
{{- $values := .Values.secretStoreService -}}
{{- if $values.secretEncryptionKey -}}
{{- $values.secretEncryptionKey -}}
{{- else if not $values.dropLegacyKey -}}
{{- $live := include "peaka.secretStore.liveLegacyKey" . -}}
{{- if $live -}}
{{- $live -}}
{{- else if $values.useFormerDefaultKey -}}
{{- include "peaka.secretStore.formerDefaultKey" . -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{- define "peaka.postgresql.fullname" -}}
{{- if .Values.postgresql.enabled -}}
{{- printf "%s-%s" .Release.Name "postgres" | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}

{{- define "peaka.postgresql.host" -}}
{{- if .Values.postgresql.enabled -}}
{{ include "peaka.postgresql.fullname" . }}.{{ .Release.Namespace }}.svc.cluster.local
{{- else -}}
{{- .Values.externalPostgresql.host -}}
{{- end -}}
{{- end -}}

{{- define "peaka.postgresql.port" -}}
{{- if .Values.postgresql.enabled -}}
{{- default 5432 .Values.postgresql.service.port -}}
{{- else -}}
{{- default 5432 .Values.externalPostgresql.port -}}
{{- end -}}
{{- end -}}

{{- define "peaka.postgresql.user" -}}
{{- if .Values.postgresql.enabled -}}
{{- .Values.postgresql.auth.username -}}
{{- else -}}
{{- .Values.externalPostgresql.username -}}
{{- end -}}
{{- end -}}

{{- define "peaka.postgresql.database" -}}
{{- if .Values.postgresql.enabled -}}
{{- .Values.postgresql.primary.database -}}
{{- else -}}
{{- .Values.externalPostgresql.database -}}
{{- end -}}
{{- end -}}

{{- define "peaka.postgresql.password" -}}
{{- if .Values.postgresql.enabled -}}
{{- .Values.postgresql.auth.password -}}
{{- else -}}
{{- .Values.externalPostgresql.password -}}
{{- end -}}
{{- end -}}

{{- define "peaka.postgresql.passwordSecretKey" -}}
{{- if .Values.postgresql.enabled -}}
{{ .Values.postgresql.auth.secretKeys.userPasswordKey }}
{{- end -}}
{{- end -}}

{{- define "peaka.postgresql.ssl" -}}
{{- if .Values.externalPostgresql.enabled -}}
{{ .Values.externalPostgresql.tls }}
{{- else -}}
false
{{- end -}}
{{- end -}}

{{- define "peaka.hive.name" -}}
{{ include "peaka.fullname" . }}-hive-metastore
{{- end -}}

{{- define "peaka.hive.port" -}}
{{ default 9083 .Values.hiveMetastore.servicePort }}
{{- end -}}

{{/*
Retries of Trino's metastore calls. A pod on a lost node stays behind the metastore Service until Kubernetes notices
(about 50 s), longer than Trino's default 30 s of retries.
*/}}
{{- define "peaka.hive.clientRetry" -}}
hive.metastore.thrift.client.connect-timeout=1s
hive.metastore.thrift.client.max-retry-time=90s
hive.metastore.thrift.client.max-retries=300
hive.metastore.thrift.client.min-backoff-delay=200ms
hive.metastore.thrift.client.max-backoff-delay=1s
{{- end -}}

{{/*
Define peaka.objectStore.host
*/}}
{{- define "peaka.objectStore.host" -}}
{{- if .Values.externalObjectStore.enabled -}}
{{- .Values.externalObjectStore.host }}
{{- else -}}
{{- include "peaka.minio.fullname" . }}.{{ .Release.Namespace }}.svc.cluster.local
{{- end -}}
{{- end -}}

{{/*
Define peaka.objectStore.region
*/}}
{{- define "peaka.objectStore.region" -}}
{{- if .Values.externalObjectStore.enabled -}}
{{- .Values.externalObjectStore.region }}
{{- else -}}
us-east-1
{{- end -}}
{{- end -}}

{{/*
Define peaka.objectStore.port
*/}}
{{- define "peaka.objectStore.port" -}}
{{- if .Values.externalObjectStore.enabled -}}
{{- default 9000 .Values.externalObjectStore.port }}
{{- else -}}
{{- include "peaka.minio.port" . }}
{{- end -}}
{{- end -}}

{{/*
Define peaka.objectStore.accessKey
*/}}
{{- define "peaka.objectStore.accessKey" -}}
{{- if .Values.externalObjectStore.enabled -}}
{{- .Values.externalObjectStore.accessKey }}
{{- else -}}
{{- include "peaka.minio.accessKey" . }}
{{- end -}}
{{- end -}}

{{/*
Define peaka.objectStore.secretKey
*/}}
{{- define "peaka.objectStore.secretKey" -}}
{{- if .Values.externalObjectStore.enabled -}}
{{- .Values.externalObjectStore.secretKey }}
{{- else -}}
{{- include "peaka.minio.secretKey" . }}
{{- end -}}
{{- end -}}

{{/*
Define peaka.objectStore.scheme
*/}}
{{- define "peaka.objectStore.scheme" -}}
{{- if .Values.externalObjectStore.enabled -}}
{{- ternary "https" "http" .Values.externalObjectStore.tls.enabled }}
{{- else -}}
http
{{- end -}}
{{- end -}}

{{/*
Define peaka.objectStore.endpoint
The scheme's default port (https:443 / http:80) is omitted so endpoints like
https://storage.googleapis.com render without a redundant ":443" suffix.
*/}}
{{- define "peaka.objectStore.endpoint" -}}
{{- $scheme := include "peaka.objectStore.scheme" . -}}
{{- $host := include "peaka.objectStore.host" . -}}
{{- $port := include "peaka.objectStore.port" . | int -}}
{{- if or (and (eq $scheme "https") (eq $port 443)) (and (eq $scheme "http") (eq $port 80)) -}}
{{- printf "%s://%s" $scheme $host -}}
{{- else -}}
{{- printf "%s://%s:%d" $scheme $host $port -}}
{{- end -}}
{{- end -}}

{{/*
Define the peaka.minio.fullname template with .Release.Name and "minio"
*/}}
{{- define "peaka.minio.fullname" -}}
{{- printf "%s-%s" .Release.Name "minio" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Set minio port
*/}}
{{- define "peaka.minio.port" }}
{{- default 9000 .Values.minio.service.port }}
{{- end }}

{{/*
Set minio accessKey
*/}}
{{- define "peaka.minio.accessKey" }}
{{- default "peaka_minio" .Values.minio.rootUser }}
{{- end }}

{{/*
Set minio secretKey
*/}}
{{- define "peaka.minio.secretKey" }}
{{- default "peaka_minio123" .Values.minio.rootPassword }}
{{- end }}

{{/*
Returns true if custom CA certificates are configured.
Safe to call even when .Values.global is nil.
*/}}
{{- define "peaka.customCA.enabled" -}}
{{- $certs := (((.Values).global).customCACertificates) -}}
{{- if $certs -}}
true
{{- end -}}
{{- end -}}

{{/*
Returns true if custom CA certificates can be imported into a writable
truststore (Java keytool import). The import needs an
emptyDir scratch volume, which hardened clusters block, so it is disabled
under global.openshiftRestricted. Node services are unaffected: they read
the pre-concatenated bundle straight from the custom-ca-certs ConfigMap.
*/}}
{{- define "peaka.customCA.importEnabled" -}}
{{- if and (eq (include "peaka.customCA.enabled" .) "true") (not (((.Values).global).openshiftRestricted)) -}}
true
{{- end -}}
{{- end -}}

{{/*
Returns true if a pre-built Java truststore was supplied via
global.customCAJavaTruststore.data - the hardened-cluster alternative to the
keytool import (mounted read-only from a Secret, no emptyDir needed).
*/}}
{{- define "peaka.customCA.javaTruststoreProvided" -}}
{{- if ((((.Values).global).customCAJavaTruststore).data) -}}
true
{{- end -}}
{{- end -}}

{{/*
Returns true if Java services have a custom-CA truststore available through
either path: the keytool import (non-restricted clusters) or a pre-built
truststore Secret. Gates the /truststore mount and JAVA_TOOL_OPTIONS.
*/}}
{{- define "peaka.customCA.javaEnabled" -}}
{{- if or (eq (include "peaka.customCA.importEnabled" .) "true") (eq (include "peaka.customCA.javaTruststoreProvided" .) "true") -}}
true
{{- end -}}
{{- end -}}

{{- define "peaka.customCA.javaTruststorePassword" -}}
{{- ((((.Values).global).customCAJavaTruststore).password) | default "changeit" -}}
{{- end -}}

{{/*
Init container that imports all custom CA certificates into the Java truststore.
Expects a dict with key "image" (container image with keytool available).
Usage: include "peaka.customCA.initContainer.java" (dict "image" "registry/image:tag")
*/}}
{{- define "peaka.customCA.initContainer.java" -}}
- name: import-custom-ca-truststore
  image: {{ .image }}
  command:
    - sh
    - -c
    - |
      CACERTS=""
      if [ -n "$JAVA_HOME" ] && [ -f "$JAVA_HOME/lib/security/cacerts" ]; then
        CACERTS="$JAVA_HOME/lib/security/cacerts"
      fi
      if [ -z "$CACERTS" ]; then
        CACERTS=$(find / -name cacerts -path "*/security/*" 2>/dev/null | head -1)
      fi
      if [ -n "$CACERTS" ]; then
        echo "Found cacerts at: $CACERTS"
        cp "$CACERTS" /truststore/cacerts
      else
        echo "No existing cacerts found, creating empty truststore"
        keytool -genkeypair -alias temp -keystore /truststore/cacerts -storepass changeit -keypass changeit -dname "CN=temp" -keyalg RSA 2>/dev/null
        keytool -delete -alias temp -keystore /truststore/cacerts -storepass changeit 2>/dev/null
      fi
      chmod 644 /truststore/cacerts
      for cert in /custom-ca-certs/*.crt; do
        BASENAME=$(basename "$cert" .crt)
        COUNT=$(grep -c 'BEGIN CERTIFICATE' "$cert")
        if [ "$COUNT" -le 1 ]; then
          echo "Importing $BASENAME ..."
          keytool -importcert -noprompt \
            -alias "$BASENAME" \
            -keystore /truststore/cacerts \
            -storepass changeit \
            -file "$cert"
        else
          IDX=0
          csplit -z -f /tmp/cert- "$cert" '/-----BEGIN CERTIFICATE-----/' '{*}' 2>/dev/null
          for part in /tmp/cert-*; do
            if grep -q 'BEGIN CERTIFICATE' "$part"; then
              echo "Importing ${BASENAME}-${IDX} ..."
              keytool -importcert -noprompt \
                -alias "${BASENAME}-${IDX}" \
                -keystore /truststore/cacerts \
                -storepass changeit \
                -file "$part"
              IDX=$((IDX + 1))
            fi
          done
          rm -f /tmp/cert-*
        fi
      done
      echo "All custom CA certificates imported into truststore"
  volumeMounts:
    - name: custom-ca-certs
      mountPath: /custom-ca-certs
      readOnly: true
    - name: custom-ca-truststore
      mountPath: /truststore
{{- end -}}

{{/*
Init container that concatenates all custom CA certificates into a single PEM bundle
for Node.js services (NODE_EXTRA_CA_CERTS).
Expects a dict with key "image" (any image with sh + cat).
Usage: include "peaka.customCA.initContainer.node" (dict "image" "registry/image:tag")
*/}}
{{- define "peaka.customCA.initContainer.node" -}}
- name: import-custom-ca-certs
  image: {{ .image }}
  command:
    - sh
    - -c
    - |
      cat /custom-ca-certs/*.crt > /custom-ca-bundle/ca-bundle.crt
      echo "Custom CA bundle created with $(grep -c 'BEGIN CERTIFICATE' /custom-ca-bundle/ca-bundle.crt) certificate(s)"
  volumeMounts:
    - name: custom-ca-certs
      mountPath: /custom-ca-certs
      readOnly: true
    - name: custom-ca-bundle
      mountPath: /custom-ca-bundle
{{- end -}}

{{/*
Hive metastore database connection - always the chart's single PostgreSQL.
*/}}
{{- define "peaka.metastore.host" -}}
{{- include "peaka.postgresql.host" . -}}
{{- end -}}

{{- define "peaka.metastore.dbName" -}}
peaka_metastore_db
{{- end -}}

{{- define "peaka.metastore.user" -}}
{{- include "peaka.postgresql.user" . -}}
{{- end -}}

{{- define "peaka.metastore.password" -}}
{{- include "peaka.postgresql.password" . -}}
{{- end -}}

{{- define "peaka.metastore.port" -}}
{{- include "peaka.postgresql.port" . -}}
{{- end -}}

{{- define "peaka.metastore.connection" -}}
postgresql
{{- end -}}

{{/*
Define the peaka.kafka.fullname template with .Release.Name and "kafka"
*/}}
{{- define "peaka.kafka.fullname" -}}
{{- printf "%s-%s" .Release.Name "kafka" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Set kafka port
*/}}
{{- define "peaka.kafka.port" }}
{{- default 9092 .Values.kafka.service.ports.client }}
{{- end }}

{{/*
Returns true if the external Kafka asks for a user name and password.
*/}}
{{- define "peaka.kafka.sasl.enabled" -}}
{{- if and .Values.externalKafka.enabled (hasPrefix "SASL_" .Values.externalKafka.securityProtocol) -}}
true
{{- end -}}
{{- end -}}

{{/*
Returns true if a client certificate is presented to the external Kafka (mTLS).
*/}}
{{- define "peaka.kafka.clientCert.enabled" -}}
{{- if and .Values.externalKafka.enabled .Values.externalKafka.clientCertificate.cert -}}
true
{{- end -}}
{{- end -}}

{{/*
Redis and Kafka user names and passwords, as environment variables of the Peaka services, base64 encoded for the data of
a Secret. Renders nothing when there are none.
*/}}
{{- define "peaka.redisKafka.credentials" -}}
{{- $env := dict -}}
{{- with .Values.externalRedis -}}
{{- if .enabled -}}
{{- $_ := set $env "REDIS_USERNAME" .username -}}
{{- $_ := set $env "REDIS_PASSWORD" .password -}}
{{- if eq .mode "sentinel" -}}
{{- $_ := set $env "REDIS_SENTINEL_USERNAME" .sentinel.username -}}
{{- $_ := set $env "REDIS_SENTINEL_PASSWORD" .sentinel.password -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- if eq (include "peaka.kafka.sasl.enabled" .) "true" -}}
{{- $_ := set $env "KAFKA_SASL_USERNAME" .Values.externalKafka.sasl.username -}}
{{- $_ := set $env "KAFKA_SASL_PASSWORD" .Values.externalKafka.sasl.password -}}
{{- end -}}
{{- range $key, $value := $env }}
{{- if $value }}
{{ $key }}: {{ toString $value | b64enc | quote }}
{{- end }}
{{- end }}
{{- end -}}

{{/*
Pod annotation that restarts the pods when the Redis or Kafka credentials change.
*/}}
{{- define "peaka.redisKafka.annotation" -}}
{{- $credentials := include "peaka.redisKafka.credentials" . -}}
{{- if eq (include "peaka.kafka.clientCert.enabled" .) "true" -}}
{{- $credentials = print $credentials (toJson .Values.externalKafka.clientCertificate) -}}
{{- end -}}
{{- if $credentials -}}
checksum/redis-kafka-credentials: {{ $credentials | sha256sum }}
{{- end -}}
{{- end -}}

{{/*
envFrom entry with the Redis and Kafka credentials.
*/}}
{{- define "peaka.redisKafka.envFrom" -}}
{{- if include "peaka.redisKafka.credentials" . -}}
- secretRef:
    name: {{ include "peaka.fullname" . }}-redis-kafka-credentials
{{- end -}}
{{- end -}}

{{/*
Volume mount and volume of the Kafka client certificate.
*/}}
{{- define "peaka.kafka.clientCert.volumeMount" -}}
{{- if eq (include "peaka.kafka.clientCert.enabled" .) "true" -}}
- name: kafka-client-cert
  mountPath: /secrets/kafka-client
  readOnly: true
{{- end -}}
{{- end -}}

{{- define "peaka.kafka.clientCert.volume" -}}
{{- if eq (include "peaka.kafka.clientCert.enabled" .) "true" -}}
- name: kafka-client-cert
  secret:
    secretName: {{ include "peaka.fullname" . }}-kafka-client-cert
{{- end -}}
{{- end -}}

{{/*
Broker addresses for the Kafka Connect deployments.
*/}}
{{- define "peaka.kafka-connect.bootstrapServers" -}}
{{- if .Values.externalKafka.enabled -}}
{{ join "," .Values.externalKafka.bootstrapServers }}
{{- else -}}
{{ printf "%s:%s" (include "peaka.kafka.fullname" . ) (include "peaka.kafka.port" . ) }}
{{- end -}}
{{- end -}}

{{/*
Kafka security settings of a Connect worker. The worker does not pass its own settings on to the producers, consumers
and admin clients of its connectors, so each of them gets the same settings under its own prefix.
*/}}
{{- define "peaka.kafka-connect.securityEnv" -}}
{{- if and .Values.externalKafka.enabled (ne .Values.externalKafka.securityProtocol "PLAINTEXT") -}}
{{- range $prefix := list "CONNECT" "CONNECT_PRODUCER" "CONNECT_CONSUMER" "CONNECT_ADMIN" }}
- name: {{ $prefix }}_SECURITY_PROTOCOL
  value: {{ $.Values.externalKafka.securityProtocol | quote }}
{{- if eq (include "peaka.kafka.sasl.enabled" $) "true" }}
- name: {{ $prefix }}_SASL_MECHANISM
  value: {{ $.Values.externalKafka.sasl.mechanism | quote }}
- name: {{ $prefix }}_SASL_JAAS_CONFIG
  valueFrom:
    secretKeyRef:
      name: {{ include "peaka.fullname" $ }}-kafka-connect-sasl
      key: jaas-config
{{- end }}
{{- if eq (include "peaka.kafka.clientCert.enabled" $) "true" }}
- name: {{ $prefix }}_SSL_KEYSTORE_TYPE
  value: PEM
- name: {{ $prefix }}_SSL_KEYSTORE_LOCATION
  value: /secrets/kafka-client/keystore.pem
{{- end }}
{{- end }}
{{- end -}}
{{- end -}}

{{/*
The JAAS entry escapes the user name and password for the quoted string it puts them in, then once more for the
properties file the Connect images write it to.
*/}}
{{- define "peaka.kafka-connect.jaasConfig" -}}
{{- $sasl := .Values.externalKafka.sasl -}}
{{- $module := ternary "org.apache.kafka.common.security.plain.PlainLoginModule" "org.apache.kafka.common.security.scram.ScramLoginModule" (eq $sasl.mechanism "PLAIN") -}}
{{- $user := toString $sasl.username | replace "\\" "\\\\" | replace "\"" "\\\"" -}}
{{- $password := toString $sasl.password | replace "\\" "\\\\" | replace "\"" "\\\"" -}}
{{- printf "%s required username=\"%s\" password=\"%s\";" $module $user $password | replace "\\" "\\\\" -}}
{{- end -}}

{{/*
Set peaka.mongodb.host
*/}}
{{- define "peaka.mongodb.host" -}}
{{- if .Values.externalMongoDB.enabled -}}
{{ .Values.externalMongoDB.host }}
{{- else -}}
{{- printf "%s-%s" .Release.Name "mongodb" | trunc 63 | trimSuffix "-" -}}.{{ .Release.Namespace }}.svc.cluster.local
{{- end -}}
{{- end -}}

{{/*
Set peaka.mongodb.port
*/}}
{{- define "peaka.mongodb.port" -}}
{{- if .Values.externalMongoDB.enabled -}}
{{ default 27017 .Values.externalMongoDB.port }}
{{- else -}}
{{ default 27017 .Values.mongodb.service.ports.mongodb }}
{{- end -}}
{{- end -}}

{{/*
Set peaka.mongodb.username
*/}}
{{- define "peaka.mongodb.username" -}}
{{- if .Values.externalMongoDB.enabled -}}
{{ .Values.externalMongoDB.auth.username }}
{{- else -}}
{{ .Values.mongodb.auth.username }}
{{- end -}}
{{- end -}}

{{/*
Set peaka.mongodb.password
*/}}
{{- define "peaka.mongodb.password" -}}
{{- if .Values.externalMongoDB.enabled -}}
{{ .Values.externalMongoDB.auth.password }}
{{- else -}}
{{ .Values.mongodb.auth.password }}
{{- end -}}
{{- end -}}

{{/*
Set peaka.mongodb.tls
Determine if TLS is enabled
*/}}
{{- define "peaka.mongodb.tls" -}}
{{- if .Values.externalMongoDB.enabled -}}
{{- .Values.externalMongoDB.tls.enabled | default false -}}
{{- else -}}
{{- .Values.mongodb.tls.enabled | default false -}}
{{- end -}}
{{- end -}}

{{/*
Set peaka.mongodb.scheme
Returns mongodb+srv if srv is enabled, otherwise mongodb
*/}}
{{- define "peaka.mongodb.scheme" -}}
{{- if and .Values.externalMongoDB.enabled .Values.externalMongoDB.srv -}}
{{- printf "mongodb+srv" -}}
{{- else -}}
{{- printf "mongodb" -}}
{{- end -}}
{{- end -}}

{{/*
Set peaka.mongodb.url
Format: mongodb[+srv]://[username:password@]host[:port][?param1&param2...]
If externalMongoDB.auth.connection_uri is set, it takes precedence over all other parameters.
If externalMongoDB.srv is true, mongodb+srv scheme is used and port is omitted.
Query parameters (tls, additionalParameters) are collected into a list and
joined with '&', then prefixed with '?' — so '?' vs '&' is handled automatically.
*/}}
{{- define "peaka.mongodb.url" -}}
{{- if and .Values.externalMongoDB.enabled .Values.externalMongoDB.auth.connection_uri -}}
{{- .Values.externalMongoDB.auth.connection_uri -}}
{{- else -}}
{{- $scheme := include "peaka.mongodb.scheme" . -}}
{{- $user   := include "peaka.mongodb.username" . -}}
{{- $pass   := include "peaka.mongodb.password" . -}}
{{- $host   := include "peaka.mongodb.host" . -}}
{{- $port   := include "peaka.mongodb.port" . -}}
{{- $tls    := include "peaka.mongodb.tls" . -}}
{{- $srv    := and .Values.externalMongoDB.enabled .Values.externalMongoDB.srv -}}

{{- $auth := "" -}}
{{- if and $user $pass -}}
  {{- $auth = printf "%s:%s@" $user $pass -}}
{{- end -}}

{{/* ── Collect all query parameters into a list ── */}}
{{- $params := list -}}

{{/* TLS param (only meaningful when not using +srv, since srv implies TLS) */}}
{{- if and (not $srv) (eq $tls "true") -}}
  {{- $params = append $params "tls=true" -}}
{{- end -}}

{{/* additionalParameters from values */}}
{{- range .Values.externalMongoDB.additionalParameters -}}
  {{- $params = append $params . -}}
{{- end -}}

{{/* Build the query string: ?p1&p2&p3 — or empty string if no params */}}
{{- $queryString := "" -}}
{{- if $params -}}
  {{- $queryString = printf "?%s" (join "&" $params) -}}
{{- end -}}

{{/* Assemble final URL */}}
{{- if $srv -}}
  {{- printf "%s://%s%s/%s" $scheme $auth $host $queryString -}}
{{- else -}}
  {{- printf "%s://%s%s:%s/%s" $scheme $auth $host $port $queryString -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{/*
Define the peaka.redis.fullname template with .Release.Name and "redis"
*/}}
{{- define "peaka.redis.fullname" -}}
{{- printf "%s-%s" .Release.Name "redis" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Define the peaka.redis-master.fullname template with .Release.Name and "redis-master"
*/}}
{{- define "peaka.redis-master.fullname" -}}
{{- printf "%s-%s" .Release.Name "redis-master" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "peaka.bigtable.database" -}}
{{- if .Values.externalPostgresql.enabled -}}
{{ .Values.externalPostgresql.bigtable.database }}
{{- else -}}
{{ .Values.postgresql.bigtable.database }}
{{- end -}}
{{- end -}}

{{/*
Define the peaka.kafka-connect.fullname template with .Release.Name and "kafka-connect"
*/}}
{{- define "peaka.kafka-connect.fullname" -}}
{{- printf "%s-%s" .Release.Name "kafka-connect" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Create a default fully qualified kafka headless name.
*/}}
{{- define "peaka.kafka-connect.kafka-headless.fullname" -}}
{{- $name := "kafka-headless" -}}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Set peaka.kafka-connect.groupId to Release Name
*/}}
{{- define "peaka.kafka-connect.groupId" -}}
{{- .Release.Name -}}-kafka-connect
{{- end -}}

{{/*
Create a default fully qualified schema registry name for kafka connect.
*/}}
{{- define "peaka.kafka-connect.cp-schema-registry.fullname" -}}
{{- printf "%s-%s" .Release.Name "kafka-connect-schema-registry" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "peaka.kafka-connect.cp-schema-registry.service-name" -}}
{{- if (index .Values "kafkaConnect" "cp-schema-registry" "url") -}}
{{- printf "%s" (index .Values "kafkaConnect" "cp-schema-registry" "url") -}}
{{- else -}}
{{- printf "http://%s:8081" (include "peaka.kafka-connect.cp-schema-registry.fullname" .) -}}
{{- end -}}
{{- end -}}

{{/*
Define the peaka.monitoring-kafka-connect.fullname template with .Release.Name and "monitoring-kafka-connect"
*/}}
{{- define "peaka.monitoring-kafka-connect.fullname" -}}
{{- printf "%s-%s" .Release.Name "monitoring-kafka-connect" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Create a default fully qualified kafka headless name.
*/}}
{{- define "peaka.monitoring-kafka-connect.kafka-headless.fullname" -}}
{{- $name := "monitoring-kafka-headless" -}}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Set peaka.monitoring-kafka-connect.groupId to Release Name
*/}}
{{- define "peaka.monitoring-kafka-connect.groupId" -}}
{{- .Release.Name -}}-monitoring-kafka-connect
{{- end -}}

{{/*
Create a default fully qualified schema registry name for monitoring kafka connect.
*/}}
{{- define "peaka.monitoring-kafka-connect.cp-schema-registry.fullname" -}}
{{- printf "%s-%s" .Release.Name "monitoring-kafka-connect-schema-registry" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "peaka.monitoring-kafka-connect.cp-schema-registry.service-name" -}}
{{- if (index .Values "monitoringKafkaConnect" "cp-schema-registry" "url") -}}
{{- printf "%s" (index .Values "monitoringKafkaConnect" "cp-schema-registry" "url") -}}
{{- else -}}
{{- printf "http://%s:8081" (include "peaka.monitoring-kafka-connect.cp-schema-registry.fullname" .) -}}
{{- end -}}
{{- end -}}

{{- define "peaka.trino.fullname" -}}
{{- printf "%s-%s" .Release.Name "trino" | trunc 63 | trimSuffix "-" -}}
{{- end }}

{{- define "peaka.trino.catalog" -}}
{{ template "peaka.trino.fullname" . }}-catalog
{{- end -}}

{{- define "peaka.trino.keytab" -}}
{{ template "peaka.trino.fullname" . }}-kerberos-keytab
{{- end -}}

{{- define "peaka.trino.worker" -}}
{{- printf "%s-%s" .Release.Name "trino-worker" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "peaka.trino.coordinator" -}}
{{- printf "%s-%s" .Release.Name "trino-coordinator" | trunc 63 | trimSuffix "-" -}}
{{- end }}

{{- define "peaka.fluentBit.fullname" -}}
{{- printf "%s-fluent-bit" (include "peaka.fullname" .) | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "peaka.openobserve.fullname" -}}
{{- printf "%s-openobserve" (include "peaka.fullname" .) | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Secret holding ZO_ROOT_USER_EMAIL / ZO_ROOT_USER_PASSWORD / ZO_ROOT_USER_TOKEN;
read by OpenObserve, and (email + token only) by the Fluent Bit openobserve output.
*/}}
{{- define "peaka.openobserve.secretName" -}}
{{- default (include "peaka.openobserve.fullname" .) .Values.logging.openobserve.existingSecret -}}
{{- end -}}

{{/*
Expand the name of Temporal.
*/}}
{{- define "peaka.temporal.name" -}}
{{- default (printf "%s-temporal" .Chart.Name) .Values.nameOverride | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Create a default fully qualified app name for Temporal.
We truncate at 63 chars because some Kubernetes name fields are limited to this (by the DNS naming spec).
If release name contains chart name it will be used as a full name.
*/}}
{{- define "peaka.temporal.fullname" -}}
{{- if .Values.temporal.fullnameOverride -}}
{{- .Values.temporal.fullnameOverride | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- $name := default (printf "%s-temporal" .Chart.Name ) .Values.temporal.nameOverride -}}
{{- if contains $name .Release.Name -}}
{{- .Release.Name | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{/*
Create Temporal name and version as used by the chart label.
*/}}
{{- define "peaka.temporal.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Create the name of the Temporal service account
*/}}
{{- define "peaka.temporal.serviceAccountName" -}}
{{ default (include "peaka.temporal.fullname" .) .Values.temporal.serviceAccount.name }}
{{- end -}}

{{/*
Define the Temporal service account as needed
*/}}
{{- define "peaka.temporal.serviceAccount" -}}
{{- if .Values.temporal.serviceAccount.create -}}
serviceAccountName: {{ include "peaka.temporal.serviceAccountName" . }}
{{- end -}}
{{- end -}}

{{/*
Create a default fully qualified Temporal component name from the full temporal name and a component name.
We truncate the full name at 63 - 1 (last dash) - len(component name) chars because some Kubernetes name fields are limited to this (by the DNS naming spec)
and we want to make sure that the component is included in the name.
*/}}
{{- define "peaka.temporal.componentname" -}}
{{- $global := index . 0 -}}
{{- $component := index . 1 | trimPrefix "-" -}}
{{- printf "%s-%s" (include "peaka.temporal.fullname" $global | trunc (sub 62 (len $component) | int) | trimSuffix "-" ) $component | trimSuffix "-" -}}
{{- end -}}

{{/*
Call nested templates.
Source: https://stackoverflow.com/a/52024583/3027614
*/}}
{{- define "peaka.temporal.call-nested" }}
{{- $dot := index . 0 }}
{{- $subchart := index . 1 }}
{{- $template := index . 2 }}
{{- include $template (dict "Chart" (dict "Name" $subchart) "Values" (index $dot.Values $subchart) "Release" $dot.Release "Capabilities" $dot.Capabilities) }}
{{- end }}

{{- define "peaka.temporal.frontend.grpcPort" -}}
{{- if $.Values.temporal.server.frontend.service.port -}}
{{- $.Values.temporal.server.frontend.service.port -}}
{{- else -}}
{{- 7233 -}}
{{- end -}}
{{- end -}}

{{- define "peaka.temporal.frontend.membershipPort" -}}
{{- if $.Values.temporal.server.frontend.service.membershipPort -}}
{{- $.Values.temporal.server.frontend.service.membershipPort -}}
{{- else -}}
{{- 6933 -}}
{{- end -}}
{{- end -}}

{{- define "peaka.temporal.history.grpcPort" -}}
{{- if $.Values.temporal.server.history.service.port -}}
{{- $.Values.temporal.server.history.service.port -}}
{{- else -}}
{{- 7234 -}}
{{- end -}}
{{- end -}}

{{- define "peaka.temporal.history.membershipPort" -}}
{{- if $.Values.temporal.server.history.service.membershipPort -}}
{{- $.Values.temporal.server.history.service.membershipPort -}}
{{- else -}}
{{- 6934 -}}
{{- end -}}
{{- end -}}

{{- define "peaka.temporal.matching.grpcPort" -}}
{{- if $.Values.temporal.server.matching.service.port -}}
{{- $.Values.temporal.server.matching.service.port -}}
{{- else -}}
{{- 7235 -}}
{{- end -}}
{{- end -}}

{{- define "peaka.temporal.matching.membershipPort" -}}
{{- if $.Values.temporal.server.matching.service.membershipPort -}}
{{- $.Values.temporal.server.matching.service.membershipPort -}}
{{- else -}}
{{- 6935 -}}
{{- end -}}
{{- end -}}

{{- define "peaka.temporal.worker.grpcPort" -}}
{{- if $.Values.temporal.server.worker.service.port -}}
{{- $.Values.temporal.server.worker.service.port -}}
{{- else -}}
{{- 7239 -}}
{{- end -}}
{{- end -}}

{{- define "peaka.temporal.worker.membershipPort" -}}
{{- if $.Values.temporal.server.worker.service.membershipPort -}}
{{- $.Values.temporal.server.worker.service.membershipPort -}}
{{- else -}}
{{- 6939 -}}
{{- end -}}
{{- end -}}

{{- define "peaka.temporal.persistence.schema" -}}
{{- if eq . "default" -}}
{{- print "temporal" -}}
{{- else -}}
{{- print . -}}
{{- end -}}
{{- end -}}

{{- define "peaka.temporal.persistence.driver" -}}
{{- print "sql" -}}
{{- end -}}

{{- define "peaka.temporal.persistence.cassandra.hosts" -}}
{{- $global := index . 0 -}}
{{- $store := index . 1 -}}
{{- $storeConfig := index $global.Values.temporal.server.config.persistence $store -}}
{{- if $storeConfig.cassandra.hosts -}}
{{- $storeConfig.cassandra.hosts | join "," -}}
{{- else if and $global.Values.temporal.cassandra.enabled (eq (include "peaka.temporal.persistence.driver" (list $global $store)) "cassandra") -}}
{{- include "peaka.temporal.cassandra.hosts" $global -}}
{{- else -}}
{{- required (printf "Please specify cassandra hosts for %s store" $store) $storeConfig.cassandra.hosts -}}
{{- end -}}
{{- end -}}

{{- define "peaka.temporal.persistence.cassandra.port" -}}
{{- $global := index . 0 -}}
{{- $store := index . 1 -}}
{{- $storeConfig := index $global.Values.temporal.server.config.persistence $store -}}
{{- if $storeConfig.cassandra.port -}}
{{- $storeConfig.cassandra.port -}}
{{- else if and $global.Values.temporal.cassandra.enabled (eq (include "peaka.temporal.persistence.driver" (list $global $store)) "cassandra") -}}
{{- $global.Values.temporal.cassandra.config.ports.cql -}}
{{- else -}}
{{- required (printf "Please specify cassandra port for %s store" $store) $storeConfig.cassandra.port -}}
{{- end -}}
{{- end -}}

{{- define "peaka.temporal.persistence.cassandra.secretName" -}}
{{- $global := index . 0 -}}
{{- $store := index . 1 -}}
{{- $storeConfig := index $global.Values.temporal.server.config.persistence $store -}}
{{- if $storeConfig.cassandra.existingSecret -}}
{{- $storeConfig.cassandra.existingSecret -}}
{{- else if $storeConfig.cassandra.password -}}
{{- include "peaka.temporal.componentname" (list $global (printf "%s-store" $store)) -}}
{{- else -}}
{{/* Cassandra password is optional, but we will create an empty secret for it */}}
{{- include "peaka.temporal.componentname" (list $global (printf "%s-store" $store)) -}}
{{- end -}}
{{- end -}}

{{- define "peaka.temporal.persistence.cassandra.secretKey" -}}
{{- $global := index . 0 -}}
{{- $store := index . 1 -}}
{{- $storeConfig := index $global.Values.temporal.server.config.persistence $store -}}
{{/* Cassandra password is optional, but we will create an empty secret for it */}}
{{- print "password" -}}
{{- end -}}

{{- define "peaka.temporal.persistence.sql.database" -}}
{{- $root := index . 0 -}}
{{- $store := index . 1 -}}
{{- if eq $store "default" -}}
{{- $root.Values.temporal.server.config.persistence.default.sql.database }}
{{- else if eq $store "visibility" -}}
{{- $root.Values.temporal.server.config.persistence.visibility.sql.database }}
{{- else -}}
{{- fail (printf "Unknown database type: %s" $store) -}}
{{- end -}}
{{- end -}}

{{- define "peaka.temporal.persistence.sql.driver" -}}
postgres12
{{- end -}}

{{- define "peaka.temporal.persistence.sql.host" -}}
{{ include "peaka.postgresql.host" . }}
{{- end -}}

{{- define "peaka.temporal.persistence.sql.port" -}}
{{ include "peaka.postgresql.port" . }}
{{- end -}}

{{- define "peaka.temporal.persistence.sql.user" -}}
{{ include "peaka.postgresql.user" . }}
{{- end -}}

{{- define "peaka.temporal.persistence.sql.password" -}}
{{ include "peaka.postgresql.password" . }}
{{- end -}}

{{- define "peaka.temporal.persistence.sql.secretName" -}}
{{- $global := index . 0 -}}
{{- $store := index . 1 -}}
{{- $storeConfig := index $global.Values.temporal.server.config.persistence $store -}}
{{- if $storeConfig.sql.existingSecret -}}
{{- $storeConfig.sql.existingSecret -}}
{{- else if $storeConfig.sql.password -}}
{{- include "peaka.temporal.componentname" (list $global (printf "%s-store" $store)) -}}
{{- else if and $global.Values.temporal.mysql.enabled (and (eq (include "peaka.temporal.persistence.driver" (list $global $store)) "sql") (eq (include "peaka.temporal.persistence.sql.driver" (list $global $store)) "mysql8")) -}}
{{- include "peaka.temporal.call-nested" (list $global "mysql" "mysql.secretName") -}}
{{- else if and $global.Values.temporal.postgresql.enabled (and (eq (include "peaka.temporal.persistence.driver" (list $global $store)) "sql") (eq (include "peaka.temporal.persistence.sql.driver" (list $global $store)) "postgres12")) -}}
{{- include "peaka.temporal.componentname" (list $global (printf "%s-store" $store)) -}}
{{- else -}}
{{- required (printf "Please specify sql password or existing secret for %s store" $store) $storeConfig.sql.existingSecret -}}
{{- end -}}
{{- end -}}

{{- define "peaka.temporal.persistence.sql.secretKey" -}}
{{- print "password" -}}
{{- end -}}

{{- define "peaka.temporal.persistence.secretName" -}}
{{- $global := index . 0 -}}
{{- $store := index . 1 -}}
{{- include (printf "peaka.temporal.persistence.%s.secretName" (include "peaka.temporal.persistence.driver" (list $global $store))) (list $global $store) -}}
{{- end -}}

{{- define "peaka.temporal.persistence.secretKey" -}}
{{- $global := index . 0 -}}
{{- $store := index . 1 -}}
{{- include (printf "peaka.temporal.persistence.%s.secretKey" (include "peaka.temporal.persistence.driver" (list $global $store))) (list $global $store) -}}
{{- end -}}

{{/*
All Temporal Cassandra hosts.
*/}}
{{- define "peaka.temporal.cassandra.hosts" -}}
{{- range $i := (until (int .Values.temporal.cassandra.config.cluster_size)) }}
{{- $cassandraName := include "peaka.temporal.call-nested" (list $ "cassandra" "cassandra.fullname") -}}
{{- printf "%s.%s.svc.cluster.local," $cassandraName $.Release.Namespace -}}
{{- end }}
{{- end -}}

{{/*
The first Temporal Cassandra host in the stateful set.
*/}}
{{- define "peaka.temporal.cassandra.host" -}}
{{- $cassandraName := include "peaka.temporal.call-nested" (list . "cassandra" "cassandra.fullname") -}}
{{- printf "%s.%s.svc.cluster.local" $cassandraName .Release.Namespace -}}
{{- end -}}

{{/*
Based on Bitnami charts method
Renders a value that contains template.
Usage:
{{ include "common.tplvalues.render" ( dict "value" .Values.path.to.the.Value "context" $) }}
*/}}
{{- define "peaka.temporal.common.tplvalues.render" -}}
    {{- if typeIs "string" .value }}
        {{- tpl .value .context }}
    {{- else }}
        {{- tpl (.value | toYaml) .context }}
    {{- end }}
{{- end -}}


{{/*
Define the peaka.permify.fullname template with .Release.Name and "permify"
*/}}
{{- define "peaka.permify.fullname" -}}
{{- printf "%s-%s" .Release.Name "permify" | trunc 63 | trimSuffix "-" -}}
{{- end -}}


{{- define "peaka.dbc.url" -}}
{{- default .Values.accessUrl.domain .Values.accessUrl.dbcDomain -}}
{{- end }}

{{- define "peaka.dbc.port" -}}
{{- default 4567 .Values.accessUrl.dbcPort -}}
{{- end }}

{{- define "peaka.connectors.defaultOauthClients" }}
  {{- if and .Values.connector.credentials.provider.google.clientId .Values.connector.credentials.provider.google.clientSecret }}
    "google": {
      "clientInfo": {
        "type": "oauth_client_info",
        "clientId": "{{ .Values.connector.credentials.provider.google.clientId }}",
        "clientSecret": "{{ .Values.connector.credentials.provider.google.clientSecret }}"
      }
    },
  {{- end }}
  {{- if and .Values.connector.credentials.provider.google_ads.clientId .Values.connector.credentials.provider.google_ads.clientSecret .Values.connector.credentials.provider.google_ads.developerToken }}
    "google_ads": {
      "clientInfo": {
        "type": "google_ads_oauth_client_info",
        "clientId": "{{ .Values.connector.credentials.provider.google_ads.clientId }}",
        "clientSecret": "{{ .Values.connector.credentials.provider.google_ads.clientSecret }}",
        "developerToken":"{{ .Values.connector.credentials.provider.google_ads.developerToken }}"
      }
    },
  {{- end }}
  {{- if and .Values.connector.credentials.provider.hubspot.clientId .Values.connector.credentials.provider.hubspot.clientSecret }}
    "hubspot": {
      "clientInfo": {
        "type": "oauth_client_info",
        "clientId": "{{ .Values.connector.credentials.provider.hubspot.clientId }}",
        "clientSecret": "{{ .Values.connector.credentials.provider.hubspot.clientSecret }}"
      }
    },
  {{- end }}
  {{- if and .Values.connector.credentials.provider.mailchimp.clientId .Values.connector.credentials.provider.mailchimp.clientSecret }}
    "mailchimp": {
      "clientInfo": {
        "type": "oauth_client_info",
        "clientId": "{{ .Values.connector.credentials.provider.mailchimp.clientId }}",
        "clientSecret": "{{ .Values.connector.credentials.provider.mailchimp.clientSecret }}"
      }
    },
  {{- end }}
  {{- if and .Values.connector.credentials.provider.slack.clientId .Values.connector.credentials.provider.slack.clientSecret }}
    "slack": {
      "clientInfo": {
        "type": "oauth_client_info",
        "clientId": "{{ .Values.connector.credentials.provider.slack.clientId }}",
        "clientSecret": "{{ .Values.connector.credentials.provider.slack.clientSecret }}"
      }
    },
  {{- end }}
  {{- if and .Values.connector.credentials.provider.intercom.clientId .Values.connector.credentials.provider.intercom.clientSecret }}
    "intercom": {
      "clientInfo": {
        "type": "oauth_client_info",
        "clientId": "{{ .Values.connector.credentials.provider.intercom.clientId }}",
        "clientSecret": "{{ .Values.connector.credentials.provider.intercom.clientSecret }}"
      }
    },
   {{- end }}
   {{- if and .Values.connector.credentials.provider.zoho_crm.clientId .Values.connector.credentials.provider.zoho_crm.clientSecret }}
    "zoho_crm": {
      "clientInfo": {
        "type": "oauth_client_info",
        "clientId": "{{ .Values.connector.credentials.provider.zoho_crm.clientId }}",
        "clientSecret": "{{ .Values.connector.credentials.provider.zoho_crm.clientSecret }}"
      }
    },
  {{- end }}
  {{- if and .Values.connector.credentials.provider.linkedin.clientId .Values.connector.credentials.provider.linkedin.clientSecret }}
    "linkedin": {
      "clientInfo": {
        "type": "oauth_client_info",
        "clientId": "{{ .Values.connector.credentials.provider.linkedin.clientId }}",
        "clientSecret": "{{ .Values.connector.credentials.provider.linkedin.clientSecret }}"
      }
    },
  {{- end }}
  {{- if and .Values.connector.credentials.provider.facebook.clientId .Values.connector.credentials.provider.facebook.clientSecret }}
    "facebook": {
      "clientInfo": {
        "type": "oauth_client_info",
        "clientId": "{{ .Values.connector.credentials.provider.facebook.clientId }}",
        "clientSecret":"{{ .Values.connector.credentials.provider.facebook.clientSecret }}"
       }
    },
  {{- end }}
  {{- if and .Values.connector.credentials.provider.pipedrive.clientId .Values.connector.credentials.provider.pipedrive.clientSecret }}
    "pipedrive": {
      "clientInfo": {
          "type": "oauth_client_info",
          "clientId": "{{ .Values.connector.credentials.provider.pipedrive.clientId }}",
          "clientSecret":"{{ .Values.connector.credentials.provider.pipedrive.clientSecret }}"
      }
    },
  {{- end }}
  {{- if and .Values.connector.credentials.provider.dynamics_365.clientId .Values.connector.credentials.provider.dynamics_365.clientSecret .Values.connector.credentials.provider.dynamics_365.tenantId }}
    "dynamics_365": {
      "clientInfo": {
        "type": "microsoft_oauth_client_info",
        "clientId": "{{ .Values.connector.credentials.provider.dynamics_365.clientId }}",
        "clientSecret": "{{ .Values.connector.credentials.provider.dynamics_365.clientSecret }}",
        "tenantId": "{{ .Values.connector.credentials.provider.dynamics_365.tenantId }}"
      }
    },
  {{- end }}
  {{- if and .Values.connector.credentials.provider.microsoft.clientId .Values.connector.credentials.provider.microsoft.clientSecret }}
    "microsoft": {
      "clientInfo": {
        "type": "oauth_client_info",
        "clientId": "{{ .Values.connector.credentials.provider.microsoft.clientId }}",
        "clientSecret": "{{ .Values.connector.credentials.provider.microsoft.clientSecret }}"
      }
    },
  {{- end }}
  {{- if and .Values.connector.credentials.provider.quickbooks_online.clientId .Values.connector.credentials.provider.quickbooks_online.clientSecret }}
    "quickbooks_online": {
      "clientInfo": {
        "type": "oauth_client_info",
        "clientId": "{{ .Values.connector.credentials.provider.quickbooks_online.clientId }}",
        "clientSecret": "{{ .Values.connector.credentials.provider.quickbooks_online.clientSecret }}"
      }
    },
  {{- end }}
{{- end }}
{{/*
Create the name of the trino service account to use
*/}}
{{- define "peaka.trino.serviceAccountName" -}}
{{- if .Values.trino.serviceAccount.create }}
{{- default (include "peaka.trino.fullname" .) .Values.trino.serviceAccount.name }}
{{- else }}
{{- default "default" .Values.trino.serviceAccount.name }}
{{- end }}
{{- end }}

{{/*
Common labels of trino
*/}}
{{- define "peaka.trino.labels" -}}
helm.sh/chart: {{ include "peaka.chart" . }}
{{ include "peaka.trino.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/*
Selector labels for trino
*/}}
{{- define "peaka.trino.selectorLabels" -}}
app.kubernetes.io/name: {{ include "peaka.trino.fullname" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
Define hive init script
*/}}
{{- define  "peaka.postgresql.initHive" -}}
CREATE DATABASE {{ include "peaka.metastore.dbName" . }} WITH OWNER {{ include "peaka.postgresql.user" . }} ;
{{- end -}}

{{/*
Define peaka role
*/}}
{{- define "peaka.postgresql.initRole" -}}
DO
$$
BEGIN
  IF NOT EXISTS (
    SELECT FROM pg_catalog.pg_roles WHERE rolname = '{{ include "peaka.postgresql.user" . }}'
  ) THEN
    CREATE ROLE {{ include "peaka.postgresql.user" . }}
      WITH LOGIN
      CREATEDB
      PASSWORD '{{ include "peaka.postgresql.password" . }}';
  END IF;
END
$$;
{{- end -}}

{{/*
Define permify init script
*/}}
{{- define "peaka.postgresql.initPermify" -}}
CREATE DATABASE {{ .Values.permify.app.database.name }} WITH OWNER {{ include "peaka.postgresql.user" . }} ;
{{- end -}}

{{/*
Define peaka db init script
*/}}
{{- define "peaka.postgresql.initPeaka" -}}
DROP DATABASE IF EXISTS {{ include "peaka.postgresql.database" . }} ;
CREATE DATABASE {{ include "peaka.postgresql.database" . }}  WITH TEMPLATE = template0 ENCODING = 'UTF8' LOCALE_PROVIDER = libc LOCALE = 'en_US.UTF-8';
ALTER DATABASE {{ include "peaka.postgresql.database" . }}  OWNER TO {{ include "peaka.postgresql.user" . }} ;
{{- end -}}

{{/*
Define peaka bigtable db init script
*/}}
{{- define "peaka.postgresql.initPeakabigtable" -}}
DROP DATABASE IF EXISTS {{ include "peaka.bigtable.database" . }} ;
CREATE DATABASE {{ include "peaka.bigtable.database" . }}  WITH TEMPLATE = template0 ENCODING = 'UTF8' LOCALE_PROVIDER = libc LOCALE = 'en_US.UTF-8';
ALTER DATABASE {{ include "peaka.bigtable.database" . }}  OWNER TO {{ include "peaka.postgresql.user" . }} ;
{{- end -}}

{{/*
Define vector extension init script
*/}}
{{- define "peaka.postgresql.initPgvector" -}}
CREATE EXTENSION IF NOT EXISTS vector;
CREATE EXTENSION IF NOT EXISTS pgcrypto;
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
{{- end -}}

{{/*
Define temporal database init script
*/}}
{{- define "peaka.postgresql.initTemporal" -}}
CREATE DATABASE {{ include "peaka.temporal.persistence.sql.database" (list $ "default") }} WITH TEMPLATE = template0 ENCODING = 'UTF8' LOCALE_PROVIDER = libc LOCALE = 'en_US.utf8';
ALTER DATABASE {{ include "peaka.temporal.persistence.sql.database" (list $ "default") }} OWNER TO {{ include "peaka.postgresql.user" . }};
{{- end -}}

{{/*
Define temporal visibility database init script
*/}}
{{- define "peaka.postgresql.initTemporalVisibility" -}}
CREATE DATABASE {{ include "peaka.temporal.persistence.sql.database" (list $ "visibility") }} WITH TEMPLATE = template0 ENCODING = 'UTF8' LOCALE_PROVIDER = libc LOCALE = 'en_US.utf8';
ALTER DATABASE {{ include "peaka.temporal.persistence.sql.database" (list $ "visibility") }} OWNER TO {{ include "peaka.postgresql.user" . }};
{{- end -}}

{{/*
Define studio schema init script
*/}}
{{- define "peaka.postgresql.initStudio" -}}
CREATE SCHEMA IF NOT EXISTS studio;
ALTER SCHEMA studio OWNER TO {{ include "peaka.postgresql.user" . }} ;
DROP FUNCTION IF EXISTS studio.gen_random_uuid();

CREATE OR REPLACE FUNCTION studio.gen_random_uuid(
  )
    RETURNS uuid
    LANGUAGE 'c'
    COST 1
    VOLATILE PARALLEL SAFE
AS '$libdir/pgcrypto', 'pg_random_uuid'
;

ALTER FUNCTION studio.gen_random_uuid() OWNER TO {{ include "peaka.postgresql.user" . }} ;

{{- end -}}

