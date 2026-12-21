# frozen_string_literal: true

require_relative "selector_replay"

class OriginReplay
  def initialize
    @ids = {}.compare_by_identity
    @lines = ["import HandlerMembership", "open Sigfactory.HandlerMembership"]
  end

  def id(owner) = @ids[owner] ||= @ids.size

  def listed(owner)
    Module.instance_method(:instance_methods).bind_call(owner, false).include?(:method_missing)
  end

  def check(host, owner, index, expected)
    rows = Module.instance_method(:ancestors).bind_call(host).map do |layer|
      # Only listing evidence is used. Never infer a body from this row.
      "(#{id(layer)}, some (.visibility #{listed(layer)}))"
    end
    answer = expected.nil? ? "none" : "some #{expected}"
    @lines << "#guard observeAt [#{rows.join(',')}] #{id(owner)} #{index} == #{answer}"
  end

  def verify = SelectorReplay.verify(@lines)
end

replay = OriginReplay.new
coincidences = 0
[true, false].repeated_permutation(2) do |local, outer|
  host = Class.new
  mod = Module.new
  host.class_eval { def method_missing(*) = 1 } if local
  mod.module_eval { def method_missing(*) = 2 } if outer
  host.include(mod)
  replay.check(host, host, 0, local)
  replay.check(host, mod, 1, outer)
  host.prepend(mod)
  raise unless host.ancestors.take(3) == [mod, host, mod]
  coincidences += 1 if replay.listed(host.ancestors.first) == local
  replay.check(host, host, 0, nil)
  replay.check(host, host, 1, local)
  replay.check(host, mod, 0, nil)
  replay.check(host, mod, 2, nil)
  replay.check(Class.new, host, 0, nil)
  if local
    host.send(:private, :method_missing)
    replay.check(host, host, 1, false)
  end
end
replay.verify
p coincidences
