#!/bin/bash

#
# Copyright (C) 2023 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

# Terminate on error
set -e

# Prepare variables for later use
images=()
# The image will be pushed to GitHub container registry
repobase="${REPOBASE:-ghcr.io/stephdl}"
# Configure the image name
reponame="qbittorrent"
# Node.js 25+ no longer ships Corepack, install it from npm
# renovate: datasource=npm packageName=corepack
corepack_version=0.36.0
qbittorrent_image="docker.io/qbittorrentofficial/qbittorrent-nox:5.3.1-1"
dufs_image="docker.io/sigoden/dufs:v0.47.0"
nginx_image="docker.io/library/nginx:1.30.8-alpine"

# Show the qBittorrent version in the About page, restore the template on exit
metadata_file="ui/public/metadata.json"
metadata_backup=$(mktemp)
cleanup() {
    cp "${metadata_backup}" "${metadata_file}"
    rm -f "${metadata_backup}"
}
cp "${metadata_file}" "${metadata_backup}"
trap cleanup EXIT
qbittorrent_tag="${qbittorrent_image##*:}"
jq --arg v "${qbittorrent_tag%-*}" \
   '.upstream_name |= gsub("version set automatically"; $v)' \
   "${metadata_file}" > "${metadata_file}.tmp" && mv "${metadata_file}.tmp" "${metadata_file}"

# Read-only rsync over SSH of the downloads
buildah build --layers --tag "${repobase}/${reponame}-rsync" rsync
images+=("${repobase}/${reponame}-rsync")

# Create a new empty container image
container=$(buildah from scratch)

# Reuse existing nodebuilder-qbittorrent container, to speed up builds
if ! buildah containers --format "{{.ContainerName}}" | grep -q nodebuilder-qbittorrent; then
    echo "Pulling NodeJS runtime..."
    buildah from --name nodebuilder-qbittorrent -v "${PWD}:/usr/src:Z" docker.io/library/node:26.13.1-slim
    buildah run nodebuilder-qbittorrent sh -c "npm install -g corepack@${corepack_version} && corepack enable"
fi

echo "Build static UI files with node..."
buildah run \
    --workingdir=/usr/src/ui \
    --env="NODE_OPTIONS=--openssl-legacy-provider" \
    nodebuilder-qbittorrent \
    sh -c "yarn install && yarn build"

# Add imageroot directory to the container image
buildah add "${container}" imageroot /imageroot
buildah add "${container}" ui/dist /ui

buildah config --entrypoint=/ \
    --label="org.nethserver.authorizations=traefik@node:routeadm node:fwadm" \
    --label="org.nethserver.tcp-ports-demand=4" \
    --label="org.nethserver.rootfull=0" \
    --label="org.nethserver.min-core=3.20.1" \
    --label="org.nethserver.volumes=downloads" \
    --label="org.nethserver.images=${qbittorrent_image} ${dufs_image} ${nginx_image} ${repobase}/${reponame}-rsync:${IMAGETAG:-latest}" \
    "${container}"
# Commit the image
buildah commit "${container}" "${repobase}/${reponame}"

# Append the image URL to the images array
images+=("${repobase}/${reponame}")

#
# NOTICE:
#
# It is possible to build and publish multiple images.
#
# 1. create another buildah container
# 2. add things to it and commit it
# 3. append the image url to the images array
#

#
# Setup CI when pushing to Github. 
# Warning! docker::// protocol expects lowercase letters (,,)
if [[ -n "${CI}" ]]; then
    # Set output value for Github Actions
    printf "images=%s\n" "${images[*],,}" >> "${GITHUB_OUTPUT}"
else
    # Just print info for manual push
    printf "Publish the images with:\n\n"
    for image in "${images[@],,}"; do printf "  buildah push %s docker://%s:%s\n" "${image}" "${image}" "${IMAGETAG:-latest}" ; done
    printf "\n"
fi
