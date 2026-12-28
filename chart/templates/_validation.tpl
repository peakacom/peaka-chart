{{- define  "peaka.validate.postgresql" }}
{{- if and (not .Values.postgresql.enabled) (not .Values.externalPostgresql.enabled) }}
{{- fail "You must enable either postgresql.enabled or externalPostgresql.enabled." }}
{{- end }}

{{- if and .Values.postgresql.enabled .Values.externalPostgresql.enabled }}
{{- fail "You cannot enable both postgresql.enabled and externalPostgresql.enabled at the same time." }}
{{- end }}
{{- end }}

{{- define "peaka.validate.objectStore" }}
{{/*
minio.enabled and externalObjectStore.enabled may both be true: every client
(env-configmap, trino catalog, hive metastore) deterministically follows
externalObjectStore when it is enabled, while the in-cluster MinIO server can
stay deployed (e.g. migration staging buckets still living there).
*/}}
{{- if and (not .Values.minio.enabled) (not .Values.externalObjectStore.enabled) -}}
{{- fail "You must enable either minio.enabled or externalObjectStore.enabled." }}
{{- end }}

{{- if .Values.externalObjectStore.enabled -}}
{{- if not .Values.externalObjectStore.accessKey -}}
{{- fail "externalObjectStore.accessKey must not be empty when externalObjectStore.enabled is true." }}
{{- end }}
{{- if not .Values.externalObjectStore.secretKey -}}
{{- fail "externalObjectStore.secretKey must not be empty when externalObjectStore.enabled is true." }}
{{- end }}
{{- end }}
{{- end }}

{{- define "peaka.validate.mongodb" }}
{{- if and .Values.mongodb.enabled .Values.externalMongoDB.enabled -}}
{{- fail "You cannot enable both mongodb.enabled and externalMongoDB.enabled at the same time." }}
{{- end }}

{{- if and (not .Values.mongodb.enabled) (not .Values.externalMongoDB.enabled) -}}
{{- fail "You must enable either mongodb.enabled or externalMongoDB.enabled." }}
{{- end -}}
{{- end }}

{{- define "peaka.validate.redis" }}
{{- $r := .Values.externalRedis -}}
{{- if and .Values.redis.enabled $r.enabled -}}
{{- fail "You cannot enable both redis.enabled and externalRedis.enabled at the same time." }}
{{- end }}
{{- if $r.enabled -}}
{{- if not (has $r.mode (list "single" "sentinel")) -}}
{{- fail (printf "externalRedis.mode must be single or sentinel, got %v." $r.mode) }}
{{- end }}
{{- if and (eq $r.mode "single") (not $r.host) -}}
{{- fail "externalRedis.host must not be empty when externalRedis.mode is single." }}
{{- end }}
{{- if and (eq $r.mode "sentinel") (or (not $r.sentinel.addresses) (not $r.sentinel.masterName)) -}}
{{- fail "externalRedis.sentinel.addresses and externalRedis.sentinel.masterName must be set when externalRedis.mode is sentinel." }}
{{- end }}
{{- end }}
{{- end }}

{{- define "peaka.validate.kafka" }}
{{- $k := .Values.externalKafka -}}
{{- if and .Values.kafka.enabled $k.enabled -}}
{{- fail "You cannot enable both kafka.enabled and externalKafka.enabled at the same time." }}
{{- end }}
{{- if $k.enabled -}}
{{- if not $k.bootstrapServers -}}
{{- fail "externalKafka.bootstrapServers must not be empty when externalKafka.enabled is true." }}
{{- end }}
{{- if not (has $k.securityProtocol (list "PLAINTEXT" "SSL" "SASL_PLAINTEXT" "SASL_SSL")) -}}
{{- fail (printf "externalKafka.securityProtocol must be PLAINTEXT, SSL, SASL_PLAINTEXT or SASL_SSL, got %v." $k.securityProtocol) }}
{{- end }}
{{- if hasPrefix "SASL_" $k.securityProtocol -}}
{{- if not (has $k.sasl.mechanism (list "PLAIN" "SCRAM-SHA-256" "SCRAM-SHA-512")) -}}
{{- fail (printf "externalKafka.sasl.mechanism must be PLAIN, SCRAM-SHA-256 or SCRAM-SHA-512, got %v." $k.sasl.mechanism) }}
{{- end }}
{{- if or (not $k.sasl.username) (not $k.sasl.password) -}}
{{- fail "externalKafka.sasl.username and externalKafka.sasl.password must be set when externalKafka.securityProtocol uses SASL." }}
{{- end }}
{{- end }}
{{- if $k.clientCertificate.cert -}}
{{- if not (hasSuffix "SSL" $k.securityProtocol) -}}
{{- fail "externalKafka.clientCertificate needs externalKafka.securityProtocol SSL or SASL_SSL." }}
{{- end }}
{{- if not (contains "BEGIN PRIVATE KEY" (toString $k.clientCertificate.key)) -}}
{{- fail "externalKafka.clientCertificate.key must be an unencrypted PKCS#8 key (BEGIN PRIVATE KEY). Convert it with: openssl pkcs8 -topk8 -nocrypt -in client.key" }}
{{- end }}
{{- end }}
{{- end }}
{{- end }}

{{- define "peaka.validate.logging" }}
{{- $fb := .Values.logging.fluentBit -}}
{{- if $fb.enabled -}}
{{- $enabled := 0 -}}
{{- range $name, $output := $fb.outputs -}}
{{- if ne $name "openobserve" -}}
{{- fail (printf "logging.fluentBit.outputs.%s is not a supported output (supported: openobserve)." $name) }}
{{- end -}}
{{- if $output.enabled -}}{{- $enabled = add1 $enabled -}}{{- end -}}
{{- end -}}
{{- if eq $enabled 0 -}}
{{- fail "logging.fluentBit.enabled is true but no logging.fluentBit.outputs.* output is enabled." }}
{{- end -}}
{{- if and $fb.outputs.openobserve.enabled (not .Values.logging.openobserve.enabled) -}}
{{- fail "logging.fluentBit.outputs.openobserve.enabled requires logging.openobserve.enabled (or disable that output)." }}
{{- end -}}
{{- end -}}
{{- if .Values.logging.openobserve.enabled -}}
{{- $days := int .Values.logging.openobserve.retentionDays -}}
{{- if and (gt $days 0) (lt $days 3) -}}
{{- fail "logging.openobserve.retentionDays must be at least 3: OpenObserve does not start with 1 or 2." }}
{{- end -}}
{{- end -}}
{{- end }}

{{- define "peaka.validate.trinoResourceGroups" }}
{{- if .Values.trino.resourceGroups.enabled -}}
{{- $l := .Values.trino.resourceGroups.limits -}}
{{- range $g := list "global" "health" "system" "tenants" "project" "other" -}}
{{- range $k := list "running" "queued" -}}
{{- $v := index ((index $l $g) | default dict) $k -}}
{{- $s := toString $v -}}
{{- if and (kindIs "float64" $v) (eq $v (float64 (int64 $v))) -}}{{- $s = toString (int64 $v) -}}{{- end -}}
{{- if not (regexMatch "^[0-9]+$" $s) -}}
{{- fail (printf "trino.resourceGroups.limits.%s.%s must be a whole number (0 or more), got %v." $g $k $v) }}
{{- end -}}
{{- end -}}
{{- end -}}
{{- if eq (int64 $l.global.running) 0 -}}
{{- fail "trino.resourceGroups.limits.global.running must be at least 1: with 0 no query ever starts." }}
{{- end -}}
{{- range $pair := list (list "project" "tenants") (list "tenants" "global") (list "system" "global") (list "health" "global") (list "other" "global") -}}
{{- $child := int64 (index $l (index $pair 0)).running -}}
{{- $parent := int64 (index $l (index $pair 1)).running -}}
{{- if gt $child $parent -}}
{{- fail (printf "trino.resourceGroups.limits.%s.running (%d) must not exceed trino.resourceGroups.limits.%s.running (%d): the parent's cap always binds." (index $pair 0) $child (index $pair 1) $parent) }}
{{- end -}}
{{- end -}}
{{- end -}}
{{- end }}

{{- /*
Compares the key ring in values with the one the install runs with, when Helm can read the cluster. Removing an old key
after a rotation is fine; losing the key new values are written with, or changing a key under the same id, is not.
*/}}
{{- define "peaka.validate.secretStoreLiveRing" }}
{{- $ring := .ring -}}
{{- $name := include "peaka.fullname" .root -}}
{{- $ns := .root.Release.Namespace -}}
{{- $active := "" -}}
{{- $deployment := lookup "apps/v1" "Deployment" $ns (printf "%s-be-secret-store-service" $name) | default dict -}}
{{- range $container := dig "spec" "template" "spec" "containers" list $deployment -}}
{{- range $env := $container.env -}}
{{- if eq $env.name "SECRET_STORE_ACTIVE_KEY" -}}{{- $active = $env.value -}}{{- end -}}
{{- end -}}
{{- end -}}
{{- $secret := lookup "v1" "Secret" $ns (printf "%s-secret-store-key" $name) | default dict -}}
{{- range $entry := splitList "," (dig "data" "SECRET_STORE_KEYS" "" $secret | b64dec) -}}
{{- $parts := splitn ":" 2 (trim $entry) -}}
{{- if hasKey $ring $parts._0 -}}
{{- if ne (get $ring $parts._0) (trim (default "" $parts._1)) -}}
{{- fail (printf "secretStoreService.encryptionKeys: key %s is not the one this install runs with under that id, so the values written with it would become unreadable. Add a new key under a new id." $parts._0) -}}
{{- end -}}
{{- else if and $active (eq $parts._0 $active) -}}
{{- fail (printf "secretStoreService.encryptionKeys lacks key %s, which this install writes with: the values written with it would become unreadable. Rotate to another key first (README, \"Moving to AES-256-GCM and rotating the key\")." $active) -}}
{{- end -}}
{{- end -}}
{{- end }}

{{- define "peaka.validate.secretStore" }}
{{- $active := toString .Values.secretStoreService.activeEncryptionKey -}}
{{- if not .Values.secretStoreService.existingSecret -}}
{{- $ids := list -}}
{{- $ring := dict -}}
{{- range $entry := splitList "," (toString .Values.secretStoreService.encryptionKeys) -}}
{{- $entry = trim $entry -}}
{{- if $entry -}}
{{- $parts := splitn ":" 2 $entry -}}
{{- if not (regexMatch "^[A-Za-z0-9_-]{1,32}$" $parts._0) -}}
{{- fail "secretStoreService.encryptionKeys must be comma-separated id:base64 pairs; an id is 1-32 letters, digits, '_' or '-'." -}}
{{- end -}}
{{- if has $parts._0 $ids -}}
{{- fail (printf "secretStoreService.encryptionKeys has the id %s twice." $parts._0) -}}
{{- end -}}
{{- if ne (len (b64dec (trim (default "" $parts._1)))) 32 -}}
{{- fail (printf "secretStoreService.encryptionKeys: key %s must be base64 of exactly 32 bytes (openssl rand -base64 32)." $parts._0) -}}
{{- end -}}
{{- $ids = append $ids $parts._0 -}}
{{- $_ := set $ring $parts._0 (trim $parts._1) -}}
{{- end -}}
{{- end -}}
{{- if and $active (not (has $active $ids)) -}}
{{- fail (printf "secretStoreService.activeEncryptionKey %s is not an id in secretStoreService.encryptionKeys." $active) -}}
{{- end -}}
{{- include "peaka.validate.secretStoreLiveRing" (dict "root" . "ring" $ring) -}}
{{- $own := toString .Values.secretStoreService.secretEncryptionKey -}}
{{- if and $own .Values.secretStoreService.useFormerDefaultKey (ne $own (include "peaka.secretStore.formerDefaultKey" .)) -}}
{{- fail "secretStoreService.useFormerDefaultKey is only for installs that never set a key, but secretStoreService.secretEncryptionKey has a key of your own. Set useFormerDefaultKey to false." -}}
{{- end -}}
{{- $live := include "peaka.secretStore.liveLegacyKey" . -}}
{{- if and $own $live (ne $own $live) -}}
{{- fail "secretStoreService.secretEncryptionKey is not the key this install runs with, so the stored values would become unreadable. Leave it empty to keep the current key." -}}
{{- end -}}
{{- $key := include "peaka.secretStore.legacyKey" . -}}
{{- if and $active (eq (len $key) 0) -}}
{{- /* legacy key dropped after the re-encryption job: v2 keys alone are enough */ -}}
{{- else if not (has (len $key) (list 16 24 32)) -}}
{{- if eq (len $key) 0 -}}
{{- fail "secretStoreService needs an encryption key. Upgrading an install that already stores data: do not create a new key. If you never set one, set secretStoreService.useFormerDefaultKey to true; if you did, set secretStoreService.secretEncryptionKey to that key (README, \"Upgrading from a chart version with a default key\"). New install: set secretStoreService.encryptionKeys to \"k1:<openssl rand -base64 32>\" and secretStoreService.activeEncryptionKey to k1." -}}
{{- end -}}
{{- fail (printf "secretStoreService.secretEncryptionKey must be 16, 24 or 32 characters (it is %d), or empty once activeEncryptionKey is set, or set secretStoreService.existingSecret to a Secret that has the key under SECRET_STORE_SECRET_KEY." (len $key)) -}}
{{- end -}}
{{- end -}}
{{- end }}
