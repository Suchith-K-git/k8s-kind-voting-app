# Kubernetes Voting Application — Docker Hub Deployment

This repository contains a multi-component voting application deployed to Kubernetes (Kind).
The three application images are pulled from the Docker Hub account `suchith004`.

## Architecture

| Component | Purpose | Image source |
|---|---|---|
| Vote | Python Flask voting frontend | `suchith004/voting-vote:v1` |
| Result | Node.js results frontend | `suchith004/voting-result:v1` |
| Worker | .NET worker that transfers votes from Redis to PostgreSQL | `suchith004/voting-worker:v1` |
| Redis | Temporary queue for incoming votes | `redis:alpine` |
| PostgreSQL | Persistent relational database | `postgres:15-alpine` |

Only Vote, Result and Worker are custom images. Redis and PostgreSQL use public upstream images.

## Prerequisites

- Docker Engine and Docker Compose plugin
- kubectl
- Kind
- A Kubernetes cluster created with Kind
- Public Docker Hub repositories:
  - `suchith004/voting-vote` with tag `v1`
  - `suchith004/voting-result` with tag `v1`
  - `suchith004/voting-worker` with tag `v1`

The Kubernetes deployments use `imagePullPolicy: Always`, so the kubelet checks Docker Hub when starting containers. Keep the repositories public unless you configure an `imagePullSecret`.

## 1. Build and push the three images

Run from the repository root:

```bash
docker login
chmod +x build-and-push-images.sh
./build-and-push-images.sh
```

The script builds each image from its own Dockerfile and pushes it to Docker Hub.

Equivalent commands:

```bash
docker build -t suchith004/voting-vote:v1 ./vote
docker build -t suchith004/voting-result:v1 ./result
docker build -t suchith004/voting-worker:v1 ./worker

docker push suchith004/voting-vote:v1
docker push suchith004/voting-result:v1
docker push suchith004/voting-worker:v1
```

Verify the images:

```bash
docker images | grep suchith004
```

Also check that all three repositories/tags are visible on https://hub.docker.com/u/suchith004.

## 2. Create the Kind cluster

If a cluster does not already exist:

```bash
kind create cluster --name voting-cluster --config kind-cluster/config.yml
```

If your existing cluster was created with a different name, keep using that cluster; do not create another one unnecessarily.

Verify:

```bash
kubectl cluster-info
kubectl get nodes -o wide
```

All nodes should show `Ready`.

## 3. Confirm the image references

The Kubernetes deployments are already configured to use your Docker Hub images:

```bash
grep -R "image:" k8s-specifications/
```

Expected application image references:

```text
suchith004/voting-vote:v1
suchith004/voting-result:v1
suchith004/voting-worker:v1
```

`imagePullPolicy: Always` is set on these three deployments. Redis and PostgreSQL remain on their public upstream images.

## 4. Deploy the application

From the repository root:

```bash
kubectl apply -f k8s-specifications/
```

Or use the helper script:

```bash
chmod +x deploy-kind.sh
./deploy-kind.sh
```

The script applies the manifests and waits for the five deployments.

## 5. Verify rollout and pods

```bash
kubectl get deployments
kubectl get pods -o wide
kubectl get services
```

Wait for all application pods to become ready:

```bash
kubectl rollout status deployment/vote
kubectl rollout status deployment/result
kubectl rollout status deployment/worker
kubectl rollout status deployment/redis
kubectl rollout status deployment/db
```

Inspect which image each Deployment uses:

```bash
kubectl get deployments \
  -o custom-columns='NAME:.metadata.name,IMAGE:.spec.template.spec.containers[*].image'
```

## 6. Access Vote and Result

The Services are configured as:

- Vote Service: `NodePort 31002`, Service port `5000`, container port `80`
- Result Service: `NodePort 31001`, Service port `5001`, container port `80`

For a Kind cluster running on an EC2 host, NodePort access from outside the host depends on the Kind `extraPortMappings` configuration and AWS security-group rules. The reliable way to test without changing the Kind cluster is port forwarding:

Terminal 1:

```bash
kubectl port-forward svc/vote 5000:5000 --address 127.0.0.1
```

Terminal 2:

```bash
kubectl port-forward svc/result 5001:5001 --address 127.0.0.1
```

On your local computer, create an SSH tunnel to the EC2 host:

```bash
ssh -i your-key.pem \
  -L 5000:127.0.0.1:5000 \
  -L 5001:127.0.0.1:5001 \
  ubuntu@YOUR_EC2_PUBLIC_IP
```

Then open:

- Voting page: http://localhost:5000
- Results page: http://localhost:5001

## 7. Troubleshooting ImagePullBackOff

First inspect the pod events:

```bash
kubectl describe pod <pod-name>
```

Check the configured image:

```bash
kubectl get deployment vote -o jsonpath='{.spec.template.spec.containers[*].image}'; echo
kubectl get deployment result -o jsonpath='{.spec.template.spec.containers[*].image}'; echo
kubectl get deployment worker -o jsonpath='{.spec.template.spec.containers[*].image}'; echo
```

Check the events:

```bash
kubectl get events --sort-by=.metadata.creationTimestamp
```

Common causes:

1. Typo in the Docker Hub username, repository or tag.
2. Image/tag has not finished pushing.
3. Docker Hub repository is private and Kubernetes has no pull secret.
4. Docker Hub pull-rate limit or network/DNS issue.
5. Image was built for an incompatible CPU architecture.

For public repositories, verify the exact tags by opening each Docker Hub repository page. If a repository is private, create a Kubernetes registry secret and add `imagePullSecrets` to the Pod template; never commit registry credentials to Git.

After fixing an image reference or pushing the missing tag:

```bash
kubectl rollout restart deployment/vote
kubectl rollout restart deployment/result
kubectl rollout restart deployment/worker

kubectl get pods -w
```

## 8. Updating an application image

Use a new tag for each release rather than overwriting `v1`.

For example, build and push `v2`, update the corresponding Deployment image to `suchith004/voting-vote:v2`, then apply:

```bash
kubectl apply -f k8s-specifications/
kubectl rollout status deployment/vote
```

This makes rollbacks and release tracking easier.

## 9. Useful commands

```bash
kubectl get all
kubectl get pods -o wide
kubectl describe deployment vote
kubectl logs deployment/vote
kubectl logs deployment/result
kubectl logs deployment/worker
kubectl get endpoints
kubectl get events --sort-by=.metadata.creationTimestamp
```

## Important notes

- `imagePullPolicy: Always` makes Kubernetes check the registry when starting a container. It does not mean the full image layers must be downloaded every time; cached layers can be reused.
- Make sure all three Docker Hub repositories are public if you do not configure an image pull secret.
- The PostgreSQL manifest currently uses `emptyDir` storage. It is suitable for a disposable learning environment, not durable production data.
- This project is a learning environment using Kind on one host, not a highly available production Kubernetes cluster.

## Observability

The repository also includes Prometheus and Grafana reference images and can be extended with the `kube-prometheus-stack` Helm chart. For installation and PromQL exercises, see the monitoring section of your project notes.

### Optional: GitHub Actions image publishing

The three workflow files can rebuild and push images when their respective source folders change on `main`. Add these repository Actions secrets under Settings -> Secrets and variables -> Actions:

- `DOCKERHUB_USERNAME` = `suchith004`
- `DOCKERHUB_TOKEN` = a Docker Hub access token (do not use your account password)

The workflows publish `latest` and `v1`. For a real release process, update the version tag in the workflow when releasing a new version.




# Grafana Username and Password Management Using Kubernetes

## 1. Introduction

When Grafana is deployed in Kubernetes, its admin username and password can be stored in a Kubernetes Secret.

We can use `kubectl` commands to:
1. Retrieve the Grafana admin username.
2. Retrieve the Grafana admin password.
3. Reset the Grafana admin password without knowing the existing password.

## 2. Prerequisites

- Kubernetes cluster
- Grafana deployed in Kubernetes
- `kubectl` configured
- Access to the Grafana pod and namespace

**My Environment:**

| Component | Value |
|---|---|
| Namespace | monitoring |
| Grafana Pod | kind-prometheus-grafana-869c544b67-jwvb6 |
| Container | grafana |
| Grafana Image | grafana/grafana:13.4.1-distroless |

## 3. Retrieve Grafana Username

Run the following command:

```bash
kubectl get secret kind-prometheus-grafana -n monitoring \
-o jsonpath='{.data.admin-user}' | base64 --decode
echo
```

**Explanation:**

- `kubectl get secret`: Retrieves a Kubernetes Secret.
- `kind-prometheus-grafana`: Name of the Secret.
- `-n monitoring`: Specifies the namespace.
- `jsonpath`: Extracts a specific field.
- `.data.admin-user`: Retrieves the admin username.
- `base64 --decode`: Decodes the Base64 value.

**Expected Output:**

```text
admin
```

## 4. Retrieve Grafana Password

Run the following command:

```bash
kubectl get secret kind-prometheus-grafana -n monitoring \
-o jsonpath='{.data.admin-password}' | base64 --decode
echo
```

**Explanation:**

- `.data.admin-password`: Extracts the admin password from the Kubernetes Secret.
- `base64 --decode`: Converts the encoded value into readable text.

**Note:** This retrieves the password currently stored in the Kubernetes Secret. It may not reflect a password reset performed directly inside Grafana.

## 5. Reset Grafana Admin Password

Sometimes we may forget the existing Grafana admin password.

We can reset it using the Grafana CLI without knowing the current password, provided we have permission to execute commands inside the Grafana container.

### Command

```bash
kubectl exec -it -n monitoring \
kind-prometheus-grafana-869c544b67-jwvb6 \
-c grafana -- \
/usr/share/grafana/bin/grafana cli admin reset-admin-password 'prom-operator'
```

**Explanation:**

| Command | Purpose |
|---|---|
| `kubectl exec` | Executes a command inside a container |
| `-it` | Enables interactive terminal mode |
| `-n monitoring` | Specifies the namespace |
| Pod name | Identifies the Grafana pod |
| `-c grafana` | Selects the Grafana container |
| `/usr/share/grafana/bin/grafana` | Grafana executable path |
| `cli` | Runs the Grafana CLI |
| `admin` | Specifies the admin command group |
| `reset-admin-password` | Resets the admin password |
| `prom-operator` | New password |

### Why are we using the full executable path?

Our Grafana image is:

```text
grafana/grafana:13.4.1-distroless
```

Distroless images are minimal container images. They do not include many common Linux utilities or a normal shell.

Therefore, commands such as:

```bash
which grafana
```

or

```bash
grafana-cli
```

may fail.

We use the full executable path instead:

```bash
/usr/share/grafana/bin/grafana
```

## 6. Grafana Login Credentials

After successfully resetting the password, use:

| Field | Value |
|---|---|
| Username | admin |
| Password | prom-operator |

**Important:** The reset command changes the password, not the username.

## 7. Important Points to Remember

1. Kubernetes Secrets store data in Base64-encoded form by default. Base64 encoding is not encryption.
2. You do not need the existing password to reset the Grafana admin password using the CLI.
3. You need suitable Kubernetes permissions to execute commands inside the Grafana container.
4. The Grafana CLI reset does not necessarily update the Kubernetes Secret.
5. A distroless image may not contain normal Linux commands such as `sh` and `which`.
6. Always use a strong, unique password in production environments.

## 8. Summary

| Task | Command |
|---|---|
| Get username | `kubectl get secret ... admin-user` |
| Get password | `kubectl get secret ... admin-password` |
| Reset password | `grafana cli admin reset-admin-password` |

**Conclusion:** Kubernetes Secrets help retrieve the configured Grafana credentials, while the Grafana CLI allows administrators to reset the admin password without knowing the previous password.
