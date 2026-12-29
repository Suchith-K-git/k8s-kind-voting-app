#!/usr/bin/env bash
set -euo pipefail

# Run from the repository root after creating the Kind cluster.
# Kubernetes pulls the three application images from Docker Hub.
# Redis and PostgreSQL continue to use their public upstream images.

echo "Checking Kubernetes cluster..."
kubectl get nodes

echo "Applying application manifests..."
kubectl apply -f k8s-specifications/

echo "Waiting for deployments..."
for deployment in db redis vote result worker; do
  kubectl rollout status "deployment/${deployment}" --timeout=240s
done

echo "Application pods:"
kubectl get pods -o wide

echo "Services:"
kubectl get services
