# frozen_string_literal: true

require_relative "../lean/selector_replay"

class LookupLeft < StandardError; end
class LookupRight < StandardError; end

module LookupOuter
  class Base; end
  class Child < Base
    def self.select(error, swap)
      if swap
        begin
          raise error
        rescue LookupRight
          2
        rescue LookupLeft
          1
        end
      else
        begin
          raise error
        rescue LookupLeft
          1
        rescue LookupRight
          2
        end
      end
    end

    def self.left = LookupLeft
  end
end

lines = ["import RescueLookup", "open Sigfactory.RescueLookup Sigfactory.MixinAlias",
         'def ids (s : String) : Nat := if s == "left" then 1 else 2',
         'def parentId (_ : Nat) := some 3',
         'def slots := ["child", "outer", "base", "root"]']
scopes = [LookupOuter::Child, LookupOuter, LookupOuter::Base]
counts = Hash.new(0)
[nil, LookupLeft, LookupRight].repeated_permutation(3) do |bindings|
  begin
    env = ['| "root" => some "left"', '| "right" => some "right"']
    scopes.zip(bindings, %w[child outer base]).each do |scope, value, slot|
      next unless value
      scope.const_set(:LookupLeft, value)
      env << %(| "#{slot}" => some "#{value.equal?(LookupLeft) ? 'left' : 'right'}")
    end
    id = LookupOuter::Child.left.equal?(LookupLeft) ? 1 : 2
    outcomes = [true, false].map { |swap| LookupOuter::Child.select(LookupRight.new, swap) }
    accepted = outcomes.uniq.size == 1
    counts[accepted] += 1
    name = "env#{counts.values.sum}"
    lines << "def #{name} : Env := fun s => match s with #{env.join(' ')} | _ => none"
    lines << "#guard target #{name} slots ids == some #{id}"
    lines << %Q(#guard review #{name} slots ["right"] ids parentId == #{accepted})
  ensure
    scopes.each { |s| s.send(:remove_const, :LookupLeft) if s.const_defined?(:LookupLeft, false) }
  end
end
SelectorReplay.verify(lines)
p counts
