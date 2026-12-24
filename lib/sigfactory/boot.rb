# frozen_string_literal: true

# What the process that reads the app loads first, with ruby's -r, before
# bin/rails: it records what models are given while the app boots.
require_relative "booted/recorders"

Sigfactory::Reflect.record_from_boot
