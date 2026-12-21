# frozen_string_literal: true

# Same-process observations. Caller must separately establish that the
# old suffix's entries, dispatch environment and method identities persist.
module PrefixInventory
  module_function

  def read(mod, method, *args)
    Module.instance_method(method).bind_call(mod, *args)
  end

  def chain(host)
    read(host, :ancestors)
  end

  # Endpoint check for a concrete public instance-method winner only.
  Snapshot = Data.define(:host, :selector, :chain, :body)

  def capture(host, selector)
    return unless selector.is_a?(Symbol) && read(host, :public_method_defined?, selector)
    Snapshot.new(host, selector, chain(host).freeze, read(host, :instance_method, selector))
  end

  def same_public_entry?(before, after)
    return false unless before && after && before.selector == after.selector &&
      BasicObject.instance_method(:equal?).bind_call(before.host, after.host)
    before.body == after.body && BasicObject.instance_method(:equal?).bind_call(before.body.owner, after.body.owner)
  end

  def rows(before, after, selector)
    return unless selector.is_a?(Symbol) && !before.empty? && after.size >= before.size
    return unless before.zip(after.last(before.size)).all? { |a,b| BasicObject.instance_method(:equal?).bind_call(a,b) }
    after.take(after.size - before.size).map do |mod|
      listed = %i[public_instance_methods protected_instance_methods private_instance_methods].any? do |method|
        read(mod, method, false).include?(selector)
      end
      blocked = if Module.method_defined?(:undefined_instance_methods)
        read(mod, :undefined_instance_methods).include?(selector)
      end
      [listed, blocked]
    end
  end
end
