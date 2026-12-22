# frozen_string_literal: true

# Synthetic declarations only. Run from the checkout under test.
require_relative "../experiments/method_ast/source_lookup"

# Top-level fallback, distinct from the enclosing module's lexical binding.
ReplayParent724 = Class.new

mixes = ["include Left, Right", "include Left; include Right",
         "prepend Left, Right", "prepend Left; prepend Right",
         "include Left; prepend Right", "include Left; include Right; include Left",
         "include Wrapper", "include Right; prepend Wrapper", "include Left; prepend Left"]
owners = %w[Left Right Shared Host]
rows = mixes.product((0...16).to_a, [false, true]).map do |mix, mask, lexical|
  skeleton = <<~SRC
    module Shared
    end
    module Left
      include Shared
    end
    module Right
      include Shared
    end
    module Wrapper
      include Left
      prepend Right
    end
    class Host
      #{mix}
    end
  SRC
  slots = SourceLookup.read(skeleton, "Host", :label).slots.map(&:owner)
  constants = owners.select.with_index { |_, i| mask[i] == 1 }
  actual = skeleton.gsub(/^(module|class) (\w+)$/) do |line|
    constants.include?($2) ? "#{line}\n  ReplayParent724 = Class.new" : line
  end
  wrapper = Module.new
  outer = lexical ? "ReplayParent724 = Class.new\n" : ""
  # Same Host and same ancestor chain. Only the nested spelling places
  # Scope in the lexical lookup path of the superclass expression.
  wrapper.module_eval(<<~SRC)
    module Scope
      #{actual}
      #{outer}
      class Host
        class Child < ReplayParent724; end
      end
    end
    class Scope::Host
      class OtherChild < ReplayParent724; end
    end
  SRC
  space = wrapper.const_get(:Scope, false)
  host = space.const_get(:Host, false)
  chain = host.ancestors.take_while { _1 != Object }.map { _1.name.split("::").last }
  parent = host.const_get(:Child, false).superclass
  fallback = lexical ? "outer" : "root"
  bindings = constants.to_h { |key| [space.const_get(key, false).const_get(:ReplayParent724, false), key] }
  bindings[ReplayParent724] = "root"
  bindings[space.const_get(:ReplayParent724, false)] = "outer" if lexical
  ruby = bindings.fetch(parent)
  raw = slots.find { constants.include?(_1) } || fallback
  # Host's own constant precedes even prepended modules. A lexical
  # binding in Scope precedes inherited bindings only in the nested form.
  qualified = bindings.fetch(host.const_get(:OtherChild, false).superclass)
  # Reusing the original class makes the change observable: Ruby checks
  # the requested parent even when the class body is empty.
  reopened = begin
    wrapper.module_eval("class Scope::Host; class Child < ReplayParent724; end; end")
    :ok
  rescue TypeError => e
    raise unless e.message.include?("superclass mismatch")
    :mismatch
  end
  inherited = slots.find { constants.include?(_1) } || "root"
  own = "Host" if constants.include?("Host")
  nested_prediction = own || (lexical ? "outer" : inherited)
  qualified_prediction = own || inherited
  {
    mix: mix, mask: mask, outer: lexical, chain_ok: slots == chain,
    reopened: reopened, nested: ruby, qualified: qualified, raw: raw,
    nested_prediction: nested_prediction, qualified_prediction: qualified_prediction
  }
end
rows.group_by { _1[:outer] }.each do |outer, group|
  p outer: outer, pairs: group.size, raw_nested_misses: group.count { _1[:nested] != _1[:raw] },
    parent_changes: group.count { _1[:nested] != _1[:qualified] },
    reopen_errors: group.count { _1[:reopened] == :mismatch }
end
bad = rows.reject do |row|
  outcome = row[:nested_prediction] == row[:qualified_prediction] ? :ok : :mismatch
  row[:reopened] == outcome && row[:chain_ok] && row[:nested] == row[:nested_prediction] &&
    row[:qualified] == row[:qualified_prediction]
end
abort bad.first.inspect unless bad.empty?
