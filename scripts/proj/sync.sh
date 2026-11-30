#!/bin/sh
set -e
# I prefer using env variables over args as it allows for cleaner reuse in workflows
: "${PROJECT:=default.project.json}"
: "${SOURCEMAP:=sourcemap.json}"
: "${UPLOAD_ASSETS:=false}"

echo "uploading assets"

if [ "$UPLOAD_ASSETS" = "true" ]; then
	asphalt sync cloud
elif [ "$UPLOAD_ASSETS" = "false" ]; then
	asphalt sync studio
elif [ "$UPLOAD_ASSETS" = "locked" ]; then
	# what a pipeline builds with: the ids of whatever is uploaded already, an asset that isn't fails the sync
	asphalt sync cloud --dry-run
	# a dry run writes no code, so the asset modules are written from the ids of the lock: that takes no key + uploads
	# nothing, + a file the dry run let through has its line in the lock or a web line of asphalt.toml
	asphalt sync debug
else
	echo "unsupported UPLOAD_ASSETS value \"$UPLOAD_ASSETS\""
	exit 1
fi