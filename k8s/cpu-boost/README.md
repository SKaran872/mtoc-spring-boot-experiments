# Kube Startup CPU Boost — Setup Notes (RQ2)

`kube-startup-cpu-boost` (repo: `google/kube-startup-cpu-boost`, referenced
by Dobrin & Sghiouar, 2024) is a Kubernetes controller that temporarily
raises a pod's CPU request/limit during startup via a mutating admission
webhook, then reverts it to the original value — **without recreating the
pod** — using the in-place Pod resource resize feature (KEP-1287,
`InPlacePodVerticalScaling`, GA behavior requires Kubernetes 1.33+ or the
feature gate enabled on 1.27+). This is exactly the mechanism Dobrin &
Sghiouar point to for JVM startup acceleration under burstable QoS.

**Important for your local Minikube/Kind cluster:** you must enable the
`InPlacePodVerticalScaling` feature gate, e.g. for Kind:

```yaml
# kind-cluster.yaml
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
featureGates:
  InPlacePodVerticalScaling: true
nodes:
  - role: control-plane
  - role: worker
```

```bash
kind create cluster --name mtoc --config kind-cluster.yaml
```

## 1. Install the operator

```bash
# Kustomize (pin to a released tag, e.g. v0.18.0)
cat <<EOF > kustomization.yaml
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization
resources:
  - https://github.com/google/kube-startup-cpu-boost?ref=v0.18.0
EOF
kubectl kustomize . | kubectl apply -f -

# OR via Helm
helm repo add kube-startup-cpu-boost https://google.github.io/kube-startup-cpu-boost
helm repo update
helm install --create-namespace -n kube-startup-cpu-boost-system \
  kube-startup-cpu-boost kube-startup-cpu-boost/kube-startup-cpu-boost
```

Verify it's running:

```bash
kubectl get pods -n kube-startup-cpu-boost-system
```

The CRD is `StartupCPUBoost` in API group `autoscaling.x-k8s.io/v1alpha1`
(cluster-scoped controller, namespaced CRs). By default the mutating
webhook also **removes any CPU limit** on the matched container while
boosted, then restores the original requests/limits once the configured
`durationPolicy` condition is met (here: Pod `Ready=True`).

## 2. Apply the StartupCPUBoost custom resources

`boost-tier0.yaml` / `boost-tier1.yaml` are the two you'll actually use for
RQ2, since the hypothesis is that CPU boosting benefits Tier 0/1 (JVM JIT)
far more than Tier 2/3 (pre-baked native heap). `boost-tier2.yaml` /
`boost-tier3.yaml` are included so you can still run the "boost enabled"
condition symmetrically across all four tiers for a complete factorial
design, even though the expected effect size is small-to-none there.

```bash
kubectl apply -f k8s/cpu-boost/boost-tier0.yaml
kubectl apply -f k8s/cpu-boost/boost-tier1.yaml
kubectl apply -f k8s/cpu-boost/boost-tier2.yaml
kubectl apply -f k8s/cpu-boost/boost-tier3.yaml
```

Note: your write-up mentioned granting "2 vCPUs for the first 10 seconds,
then scaling down to 0.5 vCPU". The operator supports two ways to define
the boosted amount — a **percentage increase** over the container's
existing request/limit, or a **fixed target** (`fixedResources`) — paired
with a **duration policy** (fixed duration OR a Pod condition). It always
reverts to the container's *original* spec value, not to an arbitrary
"scaled down" value, so "0.5 vCPU" isn't directly expressible unless
0.5 vCPU is what you set as the baseline `requests.cpu` in the deployment
itself. `boost-tier0.yaml` demonstrates both the `fixedResources` (2 vCPU)
and `fixedDuration` (10s) primitives against the 250m baseline used in
`k8s/tier0/deployment.yaml`.

## 3. RQ2 experimental protocol

For each tier:
1. **Boost disabled**: delete/don't-apply the StartupCPUBoost CR, deploy
   under `k8s/tierN/deployment.yaml` as-is (`requests.cpu: 250m`), record
   TTFR over 50 cold boots.
2. **Boost enabled**: apply the matching `boost-tierN.yaml`, redeploy,
   record TTFR over 50 cold boots under identical conditions.
3. Compute Δ TTFR (p50/p90/p99) and pull cgroup CPU-throttling metrics
   (`container_cpu_cfs_throttled_seconds_total` via metrics-server /
   cAdvisor) for both conditions.
