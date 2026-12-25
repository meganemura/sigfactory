# frozen_string_literal: true

# Asks Devise's own devise_mailer for the class that its setting names, and
# hands an object that stands for no text to each method of a class by which
# Ruby defines, runs, sends, or loads what its first argument says. It runs
# in the target's bundle and loads Devise itself, with no application.

require_relative "../../../conformance"
require_relative "record_mails"

Contracts::Conformance.run("record_mails", application: false, plan: :required) do |check|
  require "devise"
  require "devise/models/authenticatable"

  mailer = Object.const_set(:SigfactoryRecordMailer, Class.new)
  record = Object.new
  setting = check.observing do
    ::Devise.mailer = "SigfactoryRecordMailer"
    ::Devise::Models::Authenticatable.instance_method(:devise_mailer).bind_call(record).equal?(mailer)
  end

  # What may follow the record in the call: nothing, a name, code, a module.
  extra = Module.new { def total = 1 }
  rests = [[], [:total], ["def total = 1"], [extra], [:total, :total]]
  refused = check.observing do
    Contracts::RecordMails::METHODS.to_h do |name|
      came_back = rests.any? do |rest|
        on = Class.new { def total = 0 }
        begin
          on.__send__(name, record, *rest)
          true
        rescue TypeError, ArgumentError, NameError, LocalJumpError
          on.instance_methods(false) != [:total] || on.include?(extra) || on.singleton_methods(false).any?
        end
      end
      [name, !came_back]
    end
  end
  check.holds("each method refuses an object that stands for no text") { refused.values.all? }
  check.saw(setting:, refused:)
end
