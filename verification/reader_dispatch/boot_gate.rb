# frozen_string_literal: true

# Both initializers skip the replacement at boot and run it on a later load.
module BootGate
  def self.source(mode, key, replacement)
    guard = "Thread.current[:#{key}]"
    case mode
    when "array" then "[(return unless #{guard}), #{replacement}]"
    when "tap" then "gate = Object.new; def gate.tap; yield if #{guard}; end; gate.tap { #{replacement} }"
    else raise ArgumentError, mode
    end
  end
end
