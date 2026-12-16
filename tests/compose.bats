#!/usr/bin/env bats

@test "host compose keeps mongodb off host ports" {
  run yq -r '.services.mongodb.ports // [] | length' compose/docker-compose.host.yml
  [ "$status" -eq 0 ]
  [ "$output" = "0" ]
}

@test "bridge compose keeps mongodb off host ports" {
  run yq -r '.services.mongodb.ports // [] | length' compose/docker-compose.bridge.yml
  [ "$status" -eq 0 ]
  [ "$output" = "0" ]
}

@test "macvlan compose keeps mongodb off host ports" {
  run yq -r '.services.mongodb.ports // [] | length' compose/docker-compose.macvlan.example.yml
  [ "$status" -eq 0 ]
  [ "$output" = "0" ]
}

@test "host compose keeps controller on host network" {
  run yq -r '.services."omada-controller".network_mode' compose/docker-compose.host.yml
  [ "$status" -eq 0 ]
  [ "$output" = "host" ]
}

@test "host compose names private network omada-controller" {
  run yq -r '.networks."omada-controller".name' compose/docker-compose.host.yml
  [ "$status" -eq 0 ]
  [ "$output" = "omada-controller" ]
}

@test "host compose points controller at private mongodb address" {
  run yq -r '.services."omada-controller".environment.OMADA_MONGODB_URI' compose/docker-compose.host.yml
  [ "$status" -eq 0 ]
  [[ "$output" == *'@${OMADA_MONGO_IPV4:-172.28.0.10}:27017/omada'* ]]
}

@test "bridge compose uses private mongodb network" {
  run yq -r '.services.mongodb.networks[]' compose/docker-compose.bridge.yml
  [ "$status" -eq 0 ]
  [ "$output" = "omada-controller" ]
}

@test "macvlan compose uses private mongodb network" {
  run yq -r '.services.mongodb.networks[]' compose/docker-compose.macvlan.example.yml
  [ "$status" -eq 0 ]
  [ "$output" = "omada-controller" ]
}

@test "host compose controller image matches local tag contract" {
  run yq -r '.services."omada-controller".image' compose/docker-compose.host.yml
  [ "$status" -eq 0 ]
  [[ "$output" == 'local/omada-controller:${OMADA_VERSION:-6.3.0.112}' ]]
}

@test "all MongoDB defaults use 8.3 with new database and config volumes" {
  grep -qx 'MONGO_IMAGE=mongo:8.3' .env.example
  for file in compose/docker-compose.{host,bridge,macvlan.example}.yml; do
    [ "$(yq -r '.services.mongodb.image' "$file")" = '${MONGO_IMAGE:-mongo:8.3}' ]
    for kind in data config; do
      [ "$(yq -r ".volumes.\"omada-mongo-$kind\".name" "$file")" = '${COMPOSE_PROJECT_NAME}'"_omada-mongo-$kind-8-3" ]
    done
  done
  [ "$(yq -r '.services."mongodb-backup".image' compose/profiles/backup.yml)" = '${MONGO_IMAGE:-mongo:8.3}' ]
}

@test "manifest starts at the Linux fix for CVE-2026-84941 or later" {
  jq -e 'length > 0 and all(keys[]; (split(".") | map(tonumber)) >= [6,2,14,11])' release-manifests/omada-releases.json
}

@test "MongoDB uses the expected nofile limits in each deployment mode" {
  for file in compose/docker-compose.{host,bridge,macvlan.example}.yml; do
    soft=$(yq -r '.services.mongodb.ulimits.nofile.soft' "$file")
    hard=$(yq -r '.services.mongodb.ulimits.nofile.hard' "$file")
    [ "$soft" -eq 65536 ]
    [ "$hard" -eq 524288 ]
  done
}

@test "network build defaults match the release selected by CI" {
  manifest=release-manifests/omada-releases.json
  version=$(jq -r 'keys | sort_by(split(".") | map(tonumber)) | last' "$manifest")
  url=$(jq -r --arg v "$version" '.[$v].url' "$manifest")
  sha=$(jq -r --arg v "$version" '.[$v].sha256' "$manifest")
  [[ "$sha" =~ ^[0-9a-f]{64}$ ]]
  [[ "$url" == https://static.tp-link.com/*"_v${version}_linux_x64"*.tar.gz ]]
  grep -Fxq "OMADA_VERSION=$version" .env.example
  grep -Fxq "OMADA_URL=$url" .env.example
  grep -Fxq "OMADA_SHA256=$sha" .env.example
  grep -Fxq "ARG OMADA_VERSION=$version" Dockerfile
  grep -Fxq "OMADA_VERSION ?= $version" Makefile
}
