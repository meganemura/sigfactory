# frozen_string_literal: true

class EntryTarget
  def read = flag
  def explicit = flag(value: false)

  private

  def flag(value: true) = value
end

raise unless EntryTarget.new.read.equal?(true)
raise unless EntryTarget.new.explicit.equal?(false)

module EntryWrapper
  private

  def flag(value: "wrapper")
    super
  end
end

# The same bare call now forwards the wrapper's evaluated default.
EntryTarget.prepend(EntryWrapper)
raise unless EntryTarget.new.read == "wrapper"
raise unless EntryTarget.new.explicit.equal?(false)
