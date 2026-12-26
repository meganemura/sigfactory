# frozen_string_literal: true

# What the process that reads the app loads first, with ruby's -r, before
# bin/rails: it records what models are given while the app boots. RUBYOPT
# names it too, so it is loaded again where Bundler starts the process again.
# That start keeps the process id, while a Ruby that the app runs beside
# itself gets the same options with an id of its own: nothing is loaded there.
ENV["BOOT_OF_SIGFACTORY"] ||= Process.pid.to_s

if ENV["BOOT_OF_SIGFACTORY"] == Process.pid.to_s
  require_relative "booted/recorders"

  Sigfactory::Reflect.record_from_boot
end
