#!/bin/bash
export BUNDLE_GEMFILE=${CHECKOUT:?the path of the checkout}/Gemfile
cd "$1"; shift
exec bundle exec ${CHECKOUT:?the path of the checkout}/exe/sigfactory "$@"
