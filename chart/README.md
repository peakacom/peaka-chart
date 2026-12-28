# Peaka Helm Chart

This Helm chart deploys Peaka in a Kubernetes cluster.

## Prerequisites

- Kubernetes 1.22+
- Helm 3+
- PV provisioner support in the underlying infrastructure

## Installation
### Get repository
```shell
helm repo add peaka https://peaka-chart.storage.googleapis.com/charts
helm repo update
```

### Create Peaka Namespace
```shell
kubectl create namespace peaka
```

### Install Traefik CRDs
Peaka uses Traefik `IngressRoute` and `Middleware` resources for routing. The
Traefik CRDs must be applied to the cluster **before** `helm install`. Every
chart release publishes a CRD bundle alongside it, so you can apply the bundle
that matches whichever chart version you start from:

```shell
kubectl apply -f https://peaka-chart.storage.googleapis.com/crds/traefik-crds-<CHART_VERSION>.yaml
```

Replace `<CHART_VERSION>` with the chart version you intend to install (e.g.
`1.1.0-beta.12`).

**You do not need to re-apply the CRDs on every chart upgrade.** The contents
of the CRD bundle only change when this chart starts depending on a new
Traefik version. When that happens, the release notes for that chart version
will call it out explicitly and tell you to re-run the `kubectl apply` above
with the new bundle URL before running `helm upgrade`. As long as the release
notes don't say so, upgrading the chart will keep working against the CRDs you
applied at install time.

### Install
```shell
helm install -n peaka [RELEASE_NAME] peaka/peaka
```

## Upgrading to v1

### Install new Traefik CRDs
```shell
kubectl apply --server-side --force-conflicts -k https://github.com/traefik/traefik-helm-chart/traefik/crds/
```

### Upgrade Peaka
```shell
helm repo update
helm upgrade peaka peaka/peaka
```

### (Optional) Delete old Traefik CRDs
This step is optional as the upgrade will use new CRDs.
```shell
kubectl delete -k https://github.com/traefik/traefik-helm-chart/traefik/crds?ref=v20.8.0
```

## Upgrading from 1.1.0-beta.35

What an existing install has to check before it moves to a chart version after `1.1.0-beta.35`. Coming from an older
version, read the other "Upgrading" sections below as well. `<fullname>` is the release name if it contains `peaka`,
otherwise `<release>-peaka`.

| Change | Who must act |
|---|---|
| [JWT key pair is required](#1-jwt-key-pair) | Installs that never set `jwt.privateKey` and `jwt.publicKey` |
| [Secret-store key has no default](#2-secret-store-key) | Installs that never set a key **and** deploy with `helm template` or Argo CD |
| [Service keys are new](#service-keys) | Installs that deploy with `helm template` or Argo CD: set the keys, or they change with every render |
| [MinIO becomes Silo](#3-backups) | Everyone with the bundled object store: take a snapshot first |
| [New images](#4-images-permissions-and-memory) | Installs that mirror images to their own registry |
| [be-runtime-api and pgcat are gone](#6-remove-what-the-chart-no-longer-has) | Callers of `/service/runtimeapi`; installs that deploy with `kubectl apply` |
| [Fewer public paths](#5-public-paths) | Anything outside the cluster that calls the paths listed there |

### Before upgrading

#### 1. JWT key pair
The chart no longer has a built-in key pair and does not render without one. If you already set your own, keep it and
skip this step. Otherwise create one for this installation and store it like any other secret:
```shell
openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 -out private.pem
openssl pkey -in private.pem -pubout -out public.pem
kubectl create secret generic -n peaka peaka-jwt \
  --from-file=privatekey.pem=private.pem --from-file=publickey.pem=public.pem
```
```yaml
jwt:
  existingSecret: peaka-jwt
```
You can set `jwt.privateKey` and `jwt.publicKey` in values instead. Keep the line breaks of the PEM files: the chart
accepts a key that was flattened to one line, but the services cannot read it.

A new key pair signs every user out of Studio once. MCP clients connected through OAuth may have to connect again. API
keys are not affected. Use the same key pair in every later upgrade.

#### 2. Secret-store key
This key encrypts the stored credentials of your data sources. **Do not create a new one for an existing install**: the
stored credentials would become unreadable.

| | You set `secretStoreService.secretEncryptionKey` | You never set it |
|---|---|---|
| `helm upgrade` | Keep it in your values | Nothing to do, the chart keeps the current key |
| `helm template`, Argo CD | Keep it in your values | Set `secretStoreService.useFormerDefaultKey: true` |

If you never set it, the install uses a public key. After the upgrade, move to a key of your own: see
[Moving to AES-256-GCM and rotating the key](#moving-to-aes-256-gcm-and-rotating-the-key).

#### 3. Backups
- Back up Postgres. The upgrade migrates the databases, and `helm rollback` does not undo that.
- Snapshot the object store volume. The move from MinIO to Silo is forward-only: follow
  [Upgrading: MinIO to Silo](#upgrading-minio-to-silo).

#### 4. Images, permissions and memory
- Most image tags changed and `silo` is a new image. If you mirror images, list what the new version needs with your own
  values, and set `minio.image.repository` and `minio.mcImage.repository`:
  ```shell
  helm template <release> peaka/peaka --version <CHART_VERSION> -n peaka -f values.yaml \
    | grep -oE 'image: *"?[^" ]+' | sed -E 's/image: *"?//' | sort -u
  ```
- `minio.imagePullSecrets` must name the same Secret as `peakaContainerRegistryAccessSecret.name`.
- The chart creates a NetworkPolicy for secret-store. The account that deploys must be allowed to create one, or set
  `secretStoreService.networkPolicy.enabled: false`. If a workload of yours calls secret-store directly
  or scrapes its metrics, see [Network policy](#network-policy).
- The memory limit of the flow-utilities sidecar in be-data-cache and be-workflow-worker-express goes from 1536Mi to
  2560Mi. Check a ResourceQuota or LimitRange against it.
- The bundled Postgres goes from 16.1 to 16.16 on a new base OS. A post-upgrade Job,
  `<release>-postgres-collation-refresh`, updates the recorded collation version. With an external Postgres nothing changes.

#### 5. Public paths
These no longer answer from outside the cluster:
- `/service/studioapi/api/internal/...` returns 403. It is for calls between Peaka's own services.
- `/service/runtimeapi/...`: be-runtime-api was removed.
- On the JDBC port, everything except `/v1/statement` and `/v1/info`. The Trino JDBC driver uses only these two.

### Upgrading
Pass your complete values file. Do not use `--reuse-values`: it keeps the old image versions.
```shell
helm repo update
helm upgrade -n peaka <release> peaka/peaka --version <CHART_VERSION> -f values.yaml
```
Nearly every service restarts, and Studio, queries and the object store are unavailable for a short time. Upgrade in a
quiet period. When a key is missing or does not match the one in use, the command stops before it changes anything.

### After upgrading

#### 6. Remove what the chart no longer has
`helm upgrade` deletes these objects by itself. `kubectl apply` does not, so after `helm template | kubectl apply` they
keep running. Delete them:
```shell
kubectl delete -n peaka --ignore-not-found \
  deployment/<fullname>-be-runtime-api service/<fullname>-be-runtime-api \
  ingressroute.traefik.io/<fullname>-be-runtime-api-routes \
  middleware.traefik.io/<fullname>-be-runtime-api-replace-path-middleware \
  deployment/<fullname>-pgcat service/<fullname>-pgcat secret/<fullname>-pgcat serviceaccount/<fullname>-pgcat
```
Also remove `pgcat:` and `runtimeApi:` from your values file.

metadata-service no longer has a volume, its image carries the connector definitions. The chart kept the old claim on
purpose, so delete it by hand once metadata-service is ready; nothing in it is needed:
```shell
kubectl delete -n peaka --ignore-not-found pvc/<fullname>-data-be-metadata-service
```
`helm rollback` to a version with the volume fails with `no PersistentVolumeClaim with the name ... found` while the old
claim is still there. Also remove `metadataService.initContainer` and `metadataService.persistence` from your values
file, and raise `metadataService.replicaCount` only after this upgrade: during it, a second pod of the old version would
empty the volume the first one reads.

#### 7. Check the install
- All pods are ready: `kubectl get pods -n peaka`.
- secret-store can read what it stored. It starts even with a wrong key, so check it: open an existing connection in
  Studio and run a query on it.
- A JDBC client can connect and run a query.
- If the upgrade reported a failed hook, read `kubectl logs -n peaka job/<release>-postgres-collation-refresh`.

## Upgrading: pgcat removed

The chart no longer ships pgcat, the connection pooler that sat between Permify and Postgres. Permify keeps its own
connection pool (`permify.app.database.max_open_connections`) and now connects to Postgres directly. A load test with
Permify on the development environment measured 1.5 to 3 times the throughput without pgcat, and none of the 500
errors (`ERROR_CODE_SCAN`) seen through it.

### What the upgrade does
- `helm upgrade` deletes the `<release>-pgcat` Deployment, Service, Secret and ServiceAccount.
- Permify restarts once and connects to `postgresql` (or `externalPostgresql`) with the same user and database.
  Permify is unavailable for a few seconds; upgrade in a quiet period.
- Postgres sees up to `max_open_connections` (default 20) connections per Permify replica instead of pgcat's pool.
- Remove `pgcat:` from your own values file; Helm ignores it, but it no longer configures anything.

## Upgrading: Debezium Connect disabled

Debezium Connect (`kafkaConnect`, the CDC cache engine) is now disabled by default.
`monitoringKafkaConnect` is a different component and is not affected.

### Before upgrading
Run on Peaka's Postgres, in the database that holds the `studio` schema: `postgresql.primary.database` (default
`peaka_db`), or `externalPostgresql.database` (default `code2db`) with an external Postgres. For the in-cluster
Postgres with default values:
```shell
kubectl exec -n peaka <release>-postgres-0 -- psql -U peakadb -d peaka_db \
  -c "SELECT count(*) FROM studio.cdc_connection;" \
  -c "SELECT count(*) FROM studio.cache_settings WHERE cachetype = 1;"
```
A query error means the check has not run. If either count is above 0, contact Peaka before upgrading: each Postgres
CDC connection keeps a Debezium replication slot on its source database. Once Debezium Connect is gone nothing reads
that slot, and the source database keeps WAL for it without limit unless `max_slot_wal_keep_size` is set.

### What the upgrade does
- `helm upgrade` deletes the `<release>-kafka-connect` Deployment and Service. No Peaka volume or database is touched.
- CDC caches stop refreshing.
- Upgrade Studio (`studioWeb.image.tag`) together with the chart, to an image that hides the CDC cache menu. Images up
  to `v1.2.20` still show it, and creating a CDC cache from it fails.
- Leave the `<release>-kafka-connect-status`, `<release>-kafka-connect-offset` and `<release>-kafka-connect-config`
  topics in place. be-data-cache recreates them at every start and logs three `TopicExistsException` lines; this is
  expected. The `<release>-monitoring-kafka-connect-*` topics belong to `monitoringKafkaConnect`.

### Keeping CDC
Set this in your `values.yaml`:
```yaml
kafkaConnect:
  enabled: true
```
Then upgrade with that file, pinned to the chart version you upgrade to:
```shell
helm upgrade -n peaka <release> peaka/peaka --version <CHART_VERSION> -f values.yaml
```
Without `--version`, Helm skips pre-releases such as `1.1.0-beta.31` and picks the latest stable chart. Do not run
`helm upgrade` with only `--set kafkaConnect.enabled=true`: Helm then drops your previous values and uses the chart
defaults for everything else.

## Upgrading: MinIO to Silo

The bundled object store now runs [Silo](https://github.com/pgsty/silo) instead of MinIO. Upstream MinIO is archived and
its images are no longer published; Silo is the community-maintained continuation (AGPLv3, like MinIO). It reads the
same on-disk format, so `helm upgrade` keeps your buckets, objects, policies and users on the existing volume. The
chart's `minio server ...` command, the `MINIO_*` settings and the S3 and Console ports are unchanged (the image
entrypoint maps `minio` to `silo`). The images come from Peaka's registry; if you mirror images to your own registry,
copy the `silo` image by digest and set `minio.image.repository`, `minio.mcImage.repository` and the tags.

**The move is forward-only.** Once Silo has written to the volume (any object, bucket setting, policy or user change),
a MinIO server can no longer read all of it again. The way back is a snapshot taken before the upgrade.

### Before upgrading
1. Check the volume layout. It must say `"format":"xl-single"` (the chart runs a single drive):
   ```shell
   kubectl exec -n peaka deploy/<release>-minio -- cat /export/.minio.sys/format.json
   ```
2. Snapshot the volume `<release>-minio` (or take any backup your storage offers) and wait until it is ready:
   ```shell
   kubectl apply -n peaka -f - <<EOF
   apiVersion: snapshot.storage.k8s.io/v1
   kind: VolumeSnapshot
   metadata:
     name: <release>-minio-before-silo
   spec:
     volumeSnapshotClassName: <your VolumeSnapshotClass>
     source:
       persistentVolumeClaimName: <release>-minio
   EOF
   kubectl get volumesnapshot -n peaka <release>-minio-before-silo -w   # READYTOUSE true
   ```
3. The chart now sets `minio.deploymentUpdate.type: Recreate`, so the old server stops before the new one starts. The
   subchart's own default (`RollingUpdate`) would start the Silo pod while the MinIO pod still has the volume open: on
   one node both run on it for a few seconds, on another node the rollout stalls. Do not override it back.
4. Policies set on buckets or users by your own automation must be valid JSON for Silo: it answers 400 to misspelled
   keys, trailing JSON and an empty `Principal`. The chart itself sets no bucket policies.

### What the upgrade does
- `helm upgrade` replaces the `<release>-minio` pod (a short S3 outage while it restarts). The volume is reused.
- The post-upgrade job that creates buckets, users and policies runs again with the Silo image; it is idempotent.
- Root user, password and any users you created keep working. The Console on port 9001 is served by Silo.
- The server pod and the setup job pull the `silo` image with the `minio.imagePullSecrets` secret (default
  `peaka-docker-registry`).

### Rolling back
1. Scale the server down: `kubectl scale -n peaka deploy/<release>-minio --replicas=0`.
2. Delete the claim `<release>-minio` and create it again under the same name from the snapshot (`spec.dataSource` of
   kind `VolumeSnapshot`, same size and storage class). Helm never deletes this claim (`resource-policy: keep`), so
   check the snapshot is ready first: with most storage classes deleting the claim deletes the data.
3. Run the image you used before: set `minio.image` and `minio.mcImage` back to it, `helm upgrade -n peaka <release> peaka/peaka --version <CHART_VERSION> -f values.yaml`, then
   `kubectl scale -n peaka deploy/<release>-minio --replicas=1`.
Objects written after the snapshot are lost with it.

## Configuration
Some configurations must be set for Peaka to run as expected. 

- Peaka's container images are not publicly available. You will be given a `json` file containing access credentials 
  to Peaka's container image registry. You need to set `.Values.imagePullSecret.gcpRegistryAuth.password` 
  to the content of the `json` file. This will create a Kubernetes Secret of type `docker-registry`, which Peaka 
  services will use as imagePullSecret.
  The bundled MinIO also pulls from Peaka's registry. Its subchart cannot read that setting, so `minio.imagePullSecrets`
  names the secret on its own (default `peaka-docker-registry`). It must match
  `peakaContainerRegistryAccessSecret.name`. If you mirror images to your own registry, also set
  `minio.image.repository` and `minio.mcImage.repository`.


- Peaka services need to know the URL and port through which the services will be accessed beforehand. For that, you
need to fill `accessUrl` parameter in `values.yaml`. Read [Configuring Access URLs](#configuring-access-urls)
section for detailed explanation.


- Peaka appilaction utilizes [Traefik Proxy](https://traefik.io/traefik) for some internal routing configurations and 
exposing Peaka to outside world. Read [Exposing Peaka](#exposing-peaka) for more information.

### Configuring Access URLs
Before deploying Peaka, you must configure how the services will be accessed by setting the `accessUrl` parameters in `values.yaml`. These settings are crucial for:
- Proper CORS (Cross-Origin Resource Sharing) policy configuration
- Correct URI generation in API responses
- Accurate JDBC connection strings

Update the following parameters in your `values.yaml`:
- `accessUrl.domain`: The domain name or IP address where your services will be accessible (e.g., "localhost", "peaka.example.com")
- `accessUrl.scheme`: The URL scheme ("http" or "https")
- `accessUrl.port`: The port number for accessing the Studio web application (default: 8000)
- `accessUrl.dbcPort`: The port number for JDBC service connections (default: 4567)

For example, if you want to access Peaka from localhost, fill the `accessUrl` parameter as below:
```yaml
accessUrl:
  domain: "localhost"
  scheme: "http"
  port: 8000
  dbcPort: 4567
```
Install the Peaka helm chart, and run `kubectl port-forward`:
```shell
export POD_NAME=$(kubectl get pods --namespace <namespace> -l "app.kubernetes.io/name=traefik" -o jsonpath="{.items[0].metadata.name}")
kubectl port-forward $POD_NAME 8000 --namespace <namespace>
```
Now, you can access Peaka Studio web application through `http://localhost:8000`.  

Similarly, if you run
```shell
export POD_NAME=$(kubectl get pods --namespace <namespace> -l "app.kubernetes.io/name=traefik" -o jsonpath="{.items[0].metadata.name}")
kubectl port-forward $POD_NAME 4567 --namespace <namespace>
```
you can use the Peaka JDBC service using `http://localhost:4567`.

### Exposing Peaka
Peaka application is accessible through the Traefik service deployed with this chart. By default, it is only available 
inside the cluster (`ClusterIP`).

**1. Choose service type**

If you want to expose Peaka externally, update the `traefik.service.type` field in your `values.yaml`:
```yaml
traefik:
  service:
    type: LoadBalancer    # or NodePort / ClusterIP
```
- **ClusterIP** (default): Internal access only.
- **NodePort**: Expose the app on each node’s IP at a fixed port.
- **LoadBalancer**: Create an external load balancer (requires cloud provider support).

**2. Choose ports to expose**
- Peaka Studio Web Application
  - Without TLS termiantion in Peaka:
    ```yaml
    traefik:
      ports:
        web:
          expose: true
          nodePort: 30080   # set this if using NodePort or LoadBalancer, otherwise Kubernetes will assign a random port    
    ```

  - With TLS termination in Peaka:
    ```yaml
    traefik:
      ports:
        websecure:
          expose: true
          nodePort: 30443   # set this if using NodePort or LoadBalancer, otherwise Kubernetes will assign a random port
    ```

- Peaka JDBC Service
  ```yaml
  traefik:
    ports:
      dbc:
        expose: true
        nodePort: 30567     # set this if using NodePort or LoadBalancer, otherwise Kubernetes will assign a random port
  ```

For more information about Traefik's installation parameters, consult the 
[Traefik Helm Chart](https://github.com/traefik/traefik-helm-chart).

### External Redis and Kafka (optional)
The chart installs a single Redis and a single Kafka broker without authentication. To use your own servers, disable the
in-chart one and fill in `externalRedis` or `externalKafka`:
```yaml
redis:
  enabled: false
externalRedis:
  enabled: true
  mode: sentinel            # or single, with host and port
  sentinel:
    addresses: ["sentinel-1.example.com:26379", "sentinel-2.example.com:26379"]
    masterName: mymaster
    password: <password of the Sentinels, if they have one>
  password: <password of Redis>
  tls:
    enabled: true

kafka:
  enabled: false
externalKafka:
  enabled: true
  bootstrapServers: ["kafka-1.example.com:9093", "kafka-2.example.com:9093"]
  securityProtocol: SASL_SSL
  sasl:
    mechanism: SCRAM-SHA-512
    username: peaka
    password: <password>
```
- Redis works as a single server or with Sentinel, with a password or an ACL user, with or without TLS. Redis Cluster is
  not supported.
- Kafka works with `PLAINTEXT`, `SSL`, `SASL_PLAINTEXT` and `SASL_SSL`, the SASL mechanisms `PLAIN`, `SCRAM-SHA-256` and
  `SCRAM-SHA-512`, and client certificates (`externalKafka.clientCertificate`). Kerberos and OAuth are not supported.
- Put the certificate authority of a TLS server into `global.customCACertificates`, unless a public one signed it.
- User names and passwords are kept in Kubernetes Secrets. A change restarts the services that use them.
- Peaka creates its own topics, so the Kafka user must be allowed to create, describe, read and write topics and to use
  consumer groups. The topics of Kafka Connect get one replica; for more, raise the three
  `*.storage.replication.factor` settings in `monitoringKafkaConnect.configurationOverrides` (and in `kafkaConnect` if you
  use CDC) before the first install.
- The data in the in-chart Redis and Kafka is not copied to your servers.

### Log Collection (optional)
The chart can collect the logs of every container in the release namespace with
[Fluent Bit](https://fluentbit.io) and store them in a bundled [OpenObserve](https://openobserve.ai)
instance, so logs survive pod restarts and can be searched later. Both are off by default.

```yaml
logging:
  fluentBit:
    enabled: true        # DaemonSet, one pod per node
  openobserve:
    enabled: true        # StatefulSet with a 10Gi PVC
    retentionDays: 7
```

Open the OpenObserve UI with (`<fullname>` is the release name if it contains `<name>`, otherwise
`<release>-<name>`, where `<name>` is `nameOverride` or else `peaka`; `fullnameOverride` replaces it):
```shell
kubectl -n <namespace> port-forward svc/<fullname>-openobserve 5080:5080
kubectl -n <namespace> get secret <fullname>-openobserve -o jsonpath='{.data.ZO_ROOT_USER_PASSWORD}' | base64 -d
```
Then browse `http://localhost:5080` and log in with `logging.openobserve.rootUserEmail` (its value at first
install; later changes are ignored) and that password.
Logs are in the `fluent_bit_kube` stream. To supply your own credentials, create a Secret with the keys
`ZO_ROOT_USER_EMAIL`, `ZO_ROOT_USER_PASSWORD` and `ZO_ROOT_USER_TOKEN` and set
`logging.openobserve.existingSecret`. Set it also when the chart is rendered without cluster access
(Argo CD, `helm template`): the generated Secret keeps its values through `lookup`, so each such render
creates new ones that OpenObserve's root user does not match. Fluent Bit only receives the email and the
token, which OpenObserve accepts on ingestion endpoints only.

Security notes:
- Fluent Bit runs as root and mounts the node paths `/var/log/pods` and `/var/log/containers`
  (read-only) plus `/var/lib/fluent-bit/<namespace>-<release>` (read offsets). Namespaces enforcing the
  PodSecurity `baseline` or `restricted` level reject it; OpenShift needs a SCC allowing hostPath.
- On Docker-runtime nodes (e.g. RKE1) the log files live under Docker's data dir: set
  `logging.fluentBit.dockerContainersDir: /var/lib/docker/containers`. Fluent Bit can then also read every
  container's config there, including its environment (secrets such as the OpenObserve root password).
- On SELinux-enforcing nodes (e.g. OpenShift, RHEL) the default container type cannot read the log files or
  write the offsets directory: set `logging.fluentBit.securityContext.seLinuxOptions.type: spc_t` (on
  OpenShift the SCC must allow that type too).
- It tails only the release namespace's log files, though it can read every pod's log files on its node,
  and gets a namespaced Role (read pods), no cluster-wide access.
- For air-gapped installs, mirror `cr.fluentbit.io/fluent/fluent-bit` and `o2cr.ai/openobserve/openobserve`
  and set `logging.fluentBit.image` / `logging.openobserve.image` to the mirrored names.

### Sign-in with several organizations
With one organization, or without automatic single sign-on, there is nothing to set. With several organizations, the
login page asks for the organization at the first sign-in in a browser. To start with one of them instead, set its id:
```yaml
studioApi:
  defaultOrganizationId: "<organization id>"
```
Copy the id from the organization's home page in Studio. The setting only says where a sign-in starts:
- A link that names an organization or a project, and the organization used last in the browser, come first.
- Someone who is not in the default organization is signed in to the one they are in, if it uses the same single
  sign-on provider and client. In several, they choose.
- `/login?sso=choose` always asks, and `/login?organizationId=<organization id>` opens one organization.

An id that no organization has is ignored; studio-api logs a warning. The setting needs a be-studio-api and a
fe-studio-app later than the ones of chart version `1.1.0-beta.35`; older ones ignore it.

### Service keys
studio-api and data-rest each sign or hash with a key of the installation. The chart keeps both in the Secret
`<fullname>-service-keys`, and each service gets only its own:

| Key | Service | Without it |
|---|---|---|
| `GOVERNANCE_RANDOM_HASH_KEY` | studio-api, the salt of the Random hash mask | versions with this mask refuse the reads that need it |
| `PREPARED_STATEMENT_SIGNING_KEY` | data-rest, what a database driver sends back during a query | it uses a key derived from the object store's secret key |

With `helm install` and `helm upgrade` there is nothing to do: the chart makes random keys once and keeps them. With
`helm template` or Argo CD it cannot see the Secret and would make new keys with every render, so set
`serviceKeys.governanceRandomHashKey` and `serviceKeys.preparedStatementSigningKey` (for example with
`openssl rand -hex 32`), or name a Secret of your own that has both in `serviceKeys.existingSecret`.

No stored data depends on these keys. Changing one breaks only what is open at that moment: running queries, and
prepared statements of connected database drivers.

### Secret-store encryption key
secret-store encrypts the credentials of your data sources with an AES key before it writes them to the database.
The chart keeps that key in the Secret `<fullname>-secret-store-key` (key `SECRET_STORE_SECRET_KEY`), which only the
secret-store pod reads; earlier chart versions put it in the env ConfigMap that every workload reads. The value is
`secretStoreService.secretEncryptionKey` (16, 24 or 32 characters), or set `secretStoreService.existingSecret` to a
Secret you manage, with the key under `SECRET_STORE_SECRET_KEY`.

The chart has no default key: a new install does not render until one of these is set.

- `secretStoreService.existingSecret`, a Secret you manage with `SECRET_STORE_SECRET_KEY` and/or `SECRET_STORE_KEYS`.
- `secretStoreService.secretEncryptionKey` (16, 24 or 32 characters).
- `secretStoreService.encryptionKeys` with `secretStoreService.activeEncryptionKey`, which a new install can use on its
  own: `encryptionKeys: "k1:<openssl rand -base64 32>"`, `activeEncryptionKey: k1`.

Never change the key of an install that already stores data: every stored value would become unreadable.

#### Upgrading from a chart version with a default key
Chart versions up to `1.1.0-beta.35` set a public key by default. An install that never set its own key must keep using
that one until its stored values are re-encrypted:

- **With `helm upgrade`** there is nothing to do: the chart reads the key the install runs with from the cluster and
  keeps it. If values set a different key, the upgrade stops before it changes anything.
- **With `helm template` and `kubectl apply`** (or Argo CD), Helm does not read the cluster. Set
  `secretStoreService.useFormerDefaultKey: true` in your values, and keep it there until the legacy key is dropped. Set
  it only if you never gave the chart a key; otherwise keep your key in `secretEncryptionKey`. The chart cannot check
  this without the cluster, and with the wrong key secret-store starts but cannot read the stored values.

The former default key is public, so move the stored values to a key of your own with the steps below.

#### Moving to AES-256-GCM and rotating the key
secret-store images with key ring support also read and write AES-256-GCM values, under keys you can rotate:

1. Add a key and deploy; nothing is rewritten yet, new values still use the legacy key:
   `secretStoreService.encryptionKeys: "k1:<openssl rand -base64 32>"`. The upgrade restarts secret-store so it can
   read the key. With `existingSecret`, add `SECRET_STORE_KEYS` to that Secret instead and restart secret-store
   yourself (`kubectl rollout restart`); wait for the rollout before step 3, or the pods that have not reloaded
   cannot read what the others write.
2. Back up the database, then check that every stored value decrypts: `secretStoreService.reencryptJob.enabled: true`
   (dry run by default). The Job exits 1 and logs the failing keys if any value does not.
3. Write with the new key: `secretStoreService.activeEncryptionKey: k1`.
4. Rewrite the stored values: `reencryptJob.enabled: true` with `reencryptJob.dryRun: false`. Then disable the Job.
5. Once no value and no backup you may restore needs it, drop the old key: empty `secretEncryptionKey`, set
   `useFormerDefaultKey: false` and `dropLegacyKey: true`; or later remove `k1` from `encryptionKeys` after rotating to `k2` the same way (add `k2`, make it active, run the Job).

Never remove a key while a stored value or a backup you may restore still uses it: those values become unreadable.

### Network policy
`secretStoreService.networkPolicy.enabled` (default `true`) creates a NetworkPolicy that lets only the services that
call secret-store (auth, email, search, token and studio-api of this release, in the same namespace) reach its port
8080. The metrics port 9090 is closed by default. If you scrape secret-store, set
`secretStoreService.networkPolicy.metricsNamespace` to the namespace your Prometheus runs in (on OpenShift, user
workload monitoring runs in `openshift-user-workload-monitoring`). Kubelet probes are not affected.
The policy only takes effect when the cluster's CNI enforces NetworkPolicy (for example Calico, Cilium,
GKE Dataplane V2, OpenShift OVN-Kubernetes, EKS with network policy enabled). On a CNI that does not, such as plain
flannel, the object is stored and has no effect.

Set `enabled: false` if a service of yours must reach secret-store, or if the account that runs Helm may not create
NetworkPolicies in the namespace (the install or upgrade then fails with `forbidden`). The `admin` role of
Kubernetes and of OpenShift allows it.

## Sizing

Every main container sets a memory request, a memory limit and a CPU request (no CPU limits); init containers
and the Temporal schema Jobs set none. Heaps:
- be-* Java services: 70% of the memory limit (`JAVA_TOOL_OPTIONS=-XX:MaxRAMPercentage=70.0`), so raise a
  service's limit to give it more heap.
- Trino: `trino.*.jvm.maxRAMPercentage` of the limit, or a fixed `trino.*.jvm.maxHeapSize`.
- Hive metastore: `hiveMetastore.hadoopHeapSize` (MB); change it together with the limit.
- Kafka: a fixed 1 GiB (`kafka.controller.heapOpts`). Kafka Connect: 75% of the limit.
- Node services (collab, search, MCP and the flow-utilities sidecars): one fixed 768 MiB for all
  (`NODE_OPTIONS=--max-old-space-size=768`). A higher limit does not raise it; keep their limits ≥ 1Gi.

| Profile | Nodes | Values |
|---|---|---|
| Trial / PoC | 1 × 8 vCPU / 32 GiB | chart defaults (≈ 24 GiB and 6 vCPU of requests) |
| Production | 3 × 16 vCPU / 64 GiB | `-f values-production.yaml`: one Trino worker per node (36Gi), coordinator 12Gi, other requests × 1.5 |

Get the production file from the chart package and deploy that same chart, so chart and file match:
```shell
helm pull peaka/peaka --version <version> --untar --untardir <version>
helm upgrade -n peaka [RELEASE_NAME] ./<version>/peaka -f <version>/peaka/values-production.yaml -f my-values.yaml
```

### Upgrading an existing install
- Pass your own values with `-f`; do not use `--reuse-values`, which keeps the old chart's empty `resources`
  under the new heap settings (`--reset-then-reuse-values`, Helm ≥ 3.14, is fine).
- Trino's heap now follows its limit and per-node query memory defaults to 30% of the heap: the default worker
  goes from 15 GB to ≈ 5.4 GB per node, the production worker to ≈ 8.6 GB, and a coordinator-only install
  (`trino.server.workers: 0`) from 9 GB to ≈ 1.2 GB. To keep 15 GB per worker, set
  `trino.worker.config.query.maxMemoryPerNode: 15GB`; that alone fits the production worker's ≈ 28.8 GB heap.
  The default worker also needs `trino.worker.jvm.maxHeapSize: 50G` and `trino.worker.resources.limits.memory`
  ≥ 63Gi, on nodes with that much memory free.
- If you keep an override of `trino.*.jvm.maxHeapSize`, `trino.*.config.query.maxMemoryPerNode`,
  `hiveMetastore.hadoopHeapSize` or `kafkaConnect.heapOptions`, re-size it to the new limits:
  - each heap ≤ 80% of its memory limit, and for Trino heap + `jvm.maxDirectMemorySize` + 10% of the
    heap + 2 GiB ≤ the limit, or the pod is OOM-killed;
  - Trino's `maxMemoryPerNode` + `config.memory.heapHeadroomPerNode` (default 30% of the heap) < the heap,
    or Trino refuses to start (`Invalid memory configuration`) and the pod crash-loops.
- If the namespace has a ResourceQuota or LimitRange, check it against the new totals before upgrading:
  - quota ≥ the profile's requests and limits plus the rollout surge: about 35 Deployments restart at once,
    each starting its new pod before it stops the old one. With the surge that is ≈ 37 GiB / 8.7 vCPU of
    requests and ≈ 172 GiB of limits by default, ≈ 168 GiB / 10.7 vCPU and ≈ 260 GiB in production;
  - LimitRange max ≥ the largest limit (24Gi, production 36Gi), min ≤ the smallest request (32Mi / 50m);
  - `maxLimitRequestRatio`: memory ≥ 16; CPU absent, or ≥ the default CPU limit / 50m;
  - a default CPU limit re-adds CPU limits: it must be ≥ 1 (Trino's CPU request), or the Trino pods are rejected
    (request > limit). Remove it only if no quota covers `limits.cpu` and no CPU `maxLimitRequestRatio` is set,
    since no container sets its own CPU limit; a `limits.cpu` quota needs one default per container, ≈ 82 × the
    default during the rollout (production ≈ 84 ×);
  - init containers and the Temporal schema Jobs set no resources, so with a quota on requests or limits the
    LimitRange must give them defaults.
- Production: you need ≥ 3 schedulable nodes, each with ≈ 45 GiB allocatable free for Peaka, and the node that
  runs the Trino coordinator ≈ 57 GiB (`kubectl describe nodes`). Trino workers use `Recreate`, so all old
  workers stop first; if a new one stays `Pending`, run `helm rollback`.

### Tainted nodes
`global.tolerations` does not reach every pod. Also set `temporal.server.tolerations`,
`temporal.admintools.tolerations` (schema Job), `kafka.controller.tolerations`,
`mongodb.tolerations`, `redis.master.tolerations`, `minio.tolerations`, `traefik.tolerations` and
`permify.tolerations`. The in-chart Postgres has no tolerations setting: on tainted-only nodes use
`externalPostgresql`.

### Query admission control (optional)
`trino.resourceGroups.enabled: true` caps how many Trino queries run at once (Trino resource groups); queries over
a cap wait in a queue. Without it, a burst of queries can fill the coordinator and nothing finishes until it drains.
- Groups: `health` (the healthcheck), `system` (Peaka's own maintenance users `trino` and `code2db`), `tenants`
  (project users, with a cap per project) and `other` (any other user, e.g. a person connecting directly).
- Size `trino.resourceGroups.limits` per install: `running` is the cap, `queued` how many may wait; a query that
  cannot start fails with `QUERY_QUEUE_FULL` when its group or a parent group (`tenants`, `global`) already has
  `queued` queries waiting, so `global.queued` caps all groups together. Start from the defaults, then look at
  `system.runtime.queries` (columns `state`, `resource_group_id`) on a busy day: raise a cap whose group queues
  often while the cluster has CPU and memory free; lower `global` if the coordinator still stalls.
- Turning it on or changing a number restarts the Trino coordinator, which fails the queries running at that
  moment: do it in a quiet hour.
- Turning it off again needs a manual step. The coordinator's PVC is mounted at `/etc/trino`, so the first start
  with the feature on leaves empty `resource-groups.properties` and `resource-groups.json` files on that PVC, and
  Trino does not start with an empty `resource-groups.properties`. To loosen the caps without that step, keep
  `enabled: true` and raise every limit. To turn it off, set `enabled: false` (or `helm rollback` to a revision
  without it), then delete both files from the coordinator PVC (`<release>-trino-coordinator`) from a temporary
  pod that mounts it on the coordinator's node (the PVC is ReadWriteOnce), then delete the coordinator pod.
- Do not also put `resource-groups.properties` or `resource-groups.json` in `trino.coordinator.additionalConfigFiles`;
  the chart refuses to render if you do.

## Known Limitations
- If you are accessing Peaka from a hostname which is not localhost, then you need to enable TLS to access Peaka studio 
web application. If TLS is terminated before the traffic reaches Peaka app, then TLS of this chart
should be disabled by setting `tls.enabled` to false in `values.yaml`. If you plan to have Peaka terminate TLS, then set 
`tls.enabled` to true and enter certificate details in `tls.cert` and `tls.key` in `values.yaml`. 
