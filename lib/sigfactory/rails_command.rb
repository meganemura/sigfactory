# frozen_string_literal: true

# What `bin/rails` of a new Rails app does, for an app whose bin/rails is no
# Ruby file, such as a shell script that starts the command in a container.
# Workspace runs it from the app's root.
Object.const_set(:APP_PATH, File.expand_path("config/application"))
require File.expand_path("config/boot")
require "rails/commands"
