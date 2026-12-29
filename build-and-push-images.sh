#!/usr/bin/env bash
set -euo pipefail

# Build and push the three custom application images to Docker Hub.
# Login first with: docker login
DOCKERHUB_USER="${DOCKERHUB_USER:-suchith004}"
TAG="${TAG:-v1}"

docker build -t "${DOCKERHUB_USER}/voting-vote:${TAG}" ./vote
docker build -t "${DOCKERHUB_USER}/voting-result:${TAG}" ./result
docker build -t "${DOCKERHUB_USER}/voting-worker:${TAG}" ./worker

docker push "${DOCKERHUB_USER}/voting-vote:${TAG}"
docker push "${DOCKERHUB_USER}/voting-result:${TAG}"
docker push "${DOCKERHUB_USER}/voting-worker:${TAG}"

echo "Pushed:"
echo "${DOCKERHUB_USER}/voting-vote:${TAG}"
echo "${DOCKERHUB_USER}/voting-result:${TAG}"
echo "${DOCKERHUB_USER}/voting-worker:${TAG}"
