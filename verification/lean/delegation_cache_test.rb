# frozen_string_literal: true

# Run standalone against the reviewed Active Support CodeGenerator file.
require "active_support/code_generator"
require "digest"
require_relative "selector_replay"

module CacheReplay
  extend self

  def install(owner, namespace, name, id)
    return if owner.method_defined?(name)
    ActiveSupport::CodeGenerator.batch(owner, __FILE__, __LINE__) do |gen|
      gen.define_cached_method(name, namespace: namespace) do |sources|
        sources << "def #{name}(...); #{id}; end"
      end
    end
  end

  def run
    path = ActiveSupport::CodeGenerator::MethodSet.instance_method(:apply).source_location.first
    digest = "f619ec0ef6a8299994709ea95a3e9c1f3afd977a15d23b7aa71ee3ddff522ba4"
    raise "unreviewed generator" unless Digest::SHA256.file(path).hexdigest == digest
    lines = ["import DelegationCache", "open Sigfactory.DelegationCache",
             "def pins : Sigfactory.GeneratedDelegation.Pins := ⟨0,1,2,3,4⟩",
             "def state : Sigfactory.GeneratedDelegation.State := ⟨.named,[some (.body 1)],[],[],[some (.body 4)]⟩"]
    choices = [nil, 1, 2]
    plans = choices.product(choices, choices, [1, 2], [true, false])
    plans.each do |owner_id, seed, earliest, candidate, same|
      # Isolate scenarios while sharing the namespace between different owners.
      ns = Object.new
      owner = Class.new
      owner.define_method(:relay) { owner_id } if owner_id
      install(Class.new, ns, :relay, seed) if seed
      install(Class.new, ns, :other, 3)
      install(Class.new, same ? ns : Object.new, :relay, earliest) if earliest
      install(Class.new, ns, :relay, 2) if earliest
      install(owner, ns, :relay, candidate)
      actual = owner.new.relay
      prior = ['((0,"other"),3)']
      if earliest
        prior << %Q(((#{same ? 0 : 1},"relay"),#{earliest}))
        prior << '((0,"relay"),2)'
      end
      existing = owner_id ? "(some #{owner_id})" : "none"
      cache = seed ? %Q((fun k => if k = (0,"relay") then some #{seed} else none)) : "(fun _ => none)"
      args = %Q(#{existing} #{cache} [#{prior.join(",")}] ((0,"relay"),#{candidate}))
      lines << "#guard selected #{args} == #{actual}"
      lines << "#guard reuse #{args} pins state == #{actual == 1}"
    end
    SelectorReplay.verify(lines)
    puts "#{plans.size} cache histories matched"
  end
end

CacheReplay.run if $PROGRAM_NAME == __FILE__
