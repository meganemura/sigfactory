# frozen_string_literal: true

require_relative "../../../conformance"

Contracts::Conformance.run("constant_stubs", application: false, plan: :required) do |check|
  require "active_support/testing/constant_stubbing"

  helper = Object.new.extend(ActiveSupport::Testing::ConstantStubbing)
  results = check.observing do
    [true, false].to_h do |exists|
      owner = Module.new
      owner.const_set(:Price, :old) if exists
      seen = [Object.new, nil, false].map do |value|
        calls = []
        result = helper.stub_const(owner, :Price, :new, exists:) do |*args|
          calls << args
          value
        end
        check.holds("the block runs once without arguments") { calls == [[]] }
        check.holds("the binding is restored or removed") do
          exists ? owner.const_get(:Price, false) == :old : !owner.const_defined?(:Price, false)
        end
        value.equal?(result) ? "same" : "other"
      end
      [exists ? "restore" : "remove", seen]
    end
  end
  check.saw(results:)
end
