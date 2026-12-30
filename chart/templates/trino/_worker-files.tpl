{{/* The workers' configuration files, all but node.properties (see peaka.trino.cluster.environment). */}}
{{- define "peaka.trino.worker.files" }}
  jvm.config: |
    -server
  {{- if .Values.trino.worker.jvm.maxHeapSize }}
    -Xmx{{ .Values.trino.worker.jvm.maxHeapSize }}
  {{- else }}
    -XX:MaxRAMPercentage={{ .Values.trino.worker.jvm.maxRAMPercentage }}
  {{- end }}
  {{- with .Values.trino.worker.jvm.maxDirectMemorySize }}
    -XX:MaxDirectMemorySize={{ . }}
  {{- end }}
    -XX:+{{ .Values.trino.worker.jvm.gcMethod.type }}
    -XX:G1HeapRegionSize={{ .Values.trino.worker.jvm.gcMethod.g1.heapRegionSize }}
    -XX:+UseGCOverheadLimit
    -XX:+ExplicitGCInvokesConcurrent
    -XX:+HeapDumpOnOutOfMemoryError
    -XX:+ExitOnOutOfMemoryError
    -Djdk.attach.allowAttachSelf=true
    -XX:ReservedCodeCacheSize=512M
    -XX:PerMethodRecompilationCutoff=10000
    -XX:PerBytecodeRecompilationCutoff=10000
    -Djdk.nio.maxCachedBufferSize=2000000
    -Dfile.encoding=UTF-8
    -XX:+UnlockDiagnosticVMOptions
  {{- if .Values.trino.server.kerberosConfig }}
    -Djava.security.krb5.conf={{ .Values.trino.server.kerberosConfigPath }}/krb5.conf
  {{- end }}
  {{- if eq (include "peaka.customCA.javaEnabled" .) "true" }}
    -Djavax.net.ssl.trustStore=/truststore/cacerts
    -Djavax.net.ssl.trustStorePassword={{ include "peaka.customCA.javaTruststorePassword" . }}
  {{- end }}
  {{- range $configValue := .Values.trino.worker.additionalJVMConfig }}
    {{ $configValue }}
  {{- end }}

  config.properties: |
    coordinator=false
    http-server.http.port={{ .Values.trino.service.port }}
    http-server.process-forwarded=true
    query.max-memory={{ .Values.trino.server.config.query.maxMemory }}
{{- with .Values.trino.worker.config.query.maxMemoryPerNode }}
    query.max-memory-per-node={{ . }}
{{- end }}
    query.max-length={{ .Values.trino.worker.config.query.maxLength }}
    catalog.management=DYNAMIC
  {{- if .Values.trino.worker.config.memory.heapHeadroomPerNode }}
    memory.heap-headroom-per-node={{ .Values.trino.worker.config.memory.heapHeadroomPerNode }}
  {{- end }}
    discovery.uri=http://{{ template "peaka.trino.cluster.fullname" . }}:{{ .Values.trino.service.port }}
  {{- if .Values.trino.worker.gracefulShutdown.enabled }}
    # How long the worker waits after it announces SHUTTING_DOWN before it looks for running tasks, and again
    # after they finish (see the preStop hook in deployment-_worker.yaml).
    shutdown.grace-period={{ .Values.trino.worker.gracefulShutdown.gracePeriodSeconds }}s
  {{- end }}
  {{- range $configValue := .Values.trino.additionalConfigProperties }}
    {{ $configValue }}
  {{- end }}
  {{ .Values.trino.server.workerExtraConfig | indent 4 }}

{{- if .Values.trino.worker.gracefulShutdown.enabled }}
  # The preStop hook drains the worker with PUT /v1/info/state. Trino's default access control lets nobody write
  # system information, so the worker would answer 403 and keep taking tasks until it is killed. Workers do not
  # authorize queries (the coordinator does): a rule for the hook's user is all this needs to say.
  access-control.properties: |
    access-control.name=file
    security.config-file={{ .Values.trino.server.config.path }}/access-control-rules.json
  access-control-rules.json: |
    {
      "catalogs": [{ "allow": "all" }],
      "system_information": [{ "user": "{{ .Values.trino.worker.gracefulShutdown.user }}", "allow": ["read", "write"] }]
    }
{{- end }}

  exchange-manager.properties: |
    exchange-manager.name={{ .Values.trino.server.exchangeManager.name }}
  {{ if eq .Values.trino.server.exchangeManager.name  "filesystem" }}
    exchange.base-directory={{ .Values.trino.server.exchangeManager.baseDir }}
  {{- end }}  
  {{- range $configValue := .Values.trino.additionalExchangeManagerProperties }}
    {{ $configValue }}
  {{- end }}

  log.properties: |
    io.trino={{ .Values.trino.server.log.trino.level }}
  {{- range $configValue := .Values.trino.additionalLogProperties }}
    {{ $configValue }}
  {{- end }}

{{- if .Values.trino.eventListenerProperties }}
  event-listener.properties: |
  {{- range $configValue := .Values.trino.eventListenerProperties }}
    {{ $configValue }}
  {{- end }}
{{ end }}

{{- range $fileName, $fileContent := .Values.trino.server.kerberosConfig }}
  {{ $fileName | nindent 2 }}: |
    {{- $fileContent | nindent 4 }}
{{- end }}


{{- range $fileName, $fileContent := .Values.trino.server.hiveConfig }}
  {{ $fileName | nindent 2 }}: |
    {{- $fileContent | nindent 4 }}
{{- end }}

{{- range $fileName, $fileContent := .Values.trino.worker.additionalConfigFiles }}
  {{ $fileName }}: |
    {{- $fileContent | nindent 4 }}
{{- end }}
{{- end -}}
