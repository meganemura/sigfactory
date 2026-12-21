# frozen_string_literal: true

require_relative "selector_replay"

module AliasReplay
  extend self

  def replace(scope, slot, object)
    scope.send(:remove_const, slot) if scope.const_defined?(slot, false)
    scope.const_set(slot, object)
  end

  def replay(edge, copy_at, slot, write_at, restore)
    scope = Module.new
    original = Module.new
    fresh = Module.new
    root = Module.new
    replace(scope, :Current, original)
    replace(scope, :Saved, original)
    replace(scope, :AliasRef, fresh)
    root.public_send(edge, original)
    host = Class.new { def probe = :base }
    host.prepend(root)
    events = []
    3.times do |stage|
      if stage == 1
        replace(scope, :Current, fresh)
        events << '.bind "Current" (some "fresh")'
      elsif stage == 2 && restore
        replace(scope, :Current, scope.const_get(:Saved, false))
        events << '.copy "Current" "Saved"'
      end
      if stage == copy_at
        replace(scope, :AliasRef, scope.const_get(:Current, false))
        events << '.copy "AliasRef" "Current"'
      end
      next unless stage == write_at
      scope.const_get(slot, false).define_method(:probe) { :changed }
      events << %Q(.write "#{slot}")
    end
    raise unless host.ancestors.include?(original) && !host.ancestors.include?(fresh)
    [events, host.new.probe == :base]
  end

  def run
    lines = ["import MixinAlias", "open Sigfactory.MixinAlias",
             'def env : Env := fun n => if n == "AliasRef" then some "fresh" else some "original"']
    plans = %i[include prepend].product([0, 1, 2], %i[Current Saved AliasRef], [0, 1, 2], [true, false])
    plans.each do |plan|
      events, same = replay(*plan)
      lines << %Q(#guard clear ["root","original"] env [#{events.join(', ')}] == #{same})
    end
    lines << '#guard !clear ["original"] env [.bind "Current" none, .copy "X" "Current", .write "X"]'
    lines << '#guard !clear ["original"] env [.write "Current", .bind "Current" (some "fresh")]'
    lines << '#guard clear ["original"] env [.bind "Current" none, .bind "Current" (some "fresh"), .write "Current"]'
    SelectorReplay.verify(lines)
    puts "#{plans.size} histories and three invalidation checks passed"
  end
end

AliasReplay.run if $PROGRAM_NAME == __FILE__
