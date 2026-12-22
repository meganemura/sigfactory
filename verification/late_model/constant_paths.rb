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
  space = Module.new
  outer = lexical ? "ReplayParent724 = Class.new\n" : ""
  space.module_eval(actual + outer + "class Host\n class Child < ReplayParent724; end\nend\n")
  host = space.const_get(:Host, false)
  chain = host.ancestors.take_while { _1 != Object }.map { _1.name.split("::").last }
  parent = host.const_get(:Child, false).superclass
  fallback = lexical ? "outer" : "root"
  bindings = constants.to_h { |key| [space.const_get(key, false).const_get(:ReplayParent724, false), key] }
  bindings[ReplayParent724] = "root"
  bindings[space.const_get(:ReplayParent724, false)] = "outer" if lexical
  ruby = bindings.fetch(parent)
  raw = slots.find { constants.include?(_1) } || fallback
  # Only this lexical shape: class Host inside a module, then unqualified
  # use in the superclass expression. A prepended module can win a method
  # call and still lose a constant read to the enclosing lexical scopes.
  predicted = if constants.include?("Host")
                "Host"
              elsif lexical
                "outer"
              else
                raw
              end
  [mix, mask, lexical, slots == chain, ruby, raw, predicted]
end
rows.group_by { _1[2] }.each do |lexical, group|
  p lexical: lexical, cases: group.size, raw_misses: group.count { _1[4] != _1[5] },
    adjusted_misses: group.count { _1[4] != _1[6] }
end
bad = rows.reject { _1[3] && _1[4] == _1[6] }
abort bad.first.inspect unless bad.empty?
