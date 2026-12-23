# frozen_string_literal: true

# Reads Rails.env on the installed Railties, as the process has it and
# after a write, and asks it each question.
#
# Boundary: it makes no application. It puts the environment back, since
# other conformances share the process's settings.

require_relative "../../../conformance"

Contracts::Conformance.run("environment_reader", application: false, plan: :required) do |check|
  require "logger"
  require "rails"

  check.observing do
    before = Rails.env.to_s
    asked = lambda do |name|
      Rails.env = name
      [Rails.env.class.name, [Rails.env.development?, Rails.env.test?, Rails.env.production?, Rails.env.local?]]
    end
    first, development = asked.("development")
    second, preview = asked.("preview")
    own = [Rails.env.preview?, Rails.env.staging?]
    Rails.env = before
    check.saw(classes: [first, second], asked: development, written: preview, own: own)
  end
end
