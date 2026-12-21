# frozen_string_literal: true

# In-process dependency check for a synthetic query. A matching snapshot
# does not cover collaborators, refinements, mutable state or later writes.
module BooleanQueryDispatch
  PATH = %i[flag? attribute? public_send flag _read_attribute query_cast_attribute].freeze

  def self.snapshot(row)
    klass = row.singleton_class
    PATH.map do |name|
      method = klass.instance_method(name)
      visibility = %i[public private protected].find { |v| klass.public_send("#{v}_method_defined?", name) }
      raise "missing visibility" unless visibility
      [method.owner, method, visibility]
    end
  end

  def self.valid?(row, baseline)
    snapshot(row) == baseline
  rescue NameError
    false
  end

  def self.trace(row)
    calls = []
    observer = TracePoint.new(:call, :c_call) do |event|
      calls << event.callee_id if row.equal?(event.self)
    end
    observer.enable { row.flag? }
    calls
  end
end
