# frozen_string_literal: true

require "active_record"
require_relative "finder_constant"

module VerifiedChanges
  class FinderDispatch < FinderConstant
    # Capture in a clean process before loading application overrides.
    def self.pin
      [ActiveRecord::Core::ClassMethods, ActiveRecord::Querying].map do |owner|
        method = owner.instance_method(:find)
        iseq = RubyVM::InstructionSequence.of(method)
        raise Unknown unless iseq && method.owner.equal?(owner) && method.original_name == :find
        [owner, iseq].freeze
      end.freeze
    end

    def self.identify(method, pinned)
      return ".blocked" unless method
      iseq = RubyVM::InstructionSequence.of(method)
      index = pinned.index do |owner, body|
        method.original_name == :find && method.owner.equal?(owner) && body.equal?(iseq)
      end
      ".body #{index ? index + 1 : 0}"
    end

    def self.slots(model, pinned)
      return %w[.blocked .blocked] unless model < ActiveRecord::Base
      first = model.public_method(:find)
      [identify(first, pinned), identify(first.super_method, pinned)]
    rescue NameError
      %w[.blocked .blocked]
    end

    def self.standard?(controller, nesting, path, model, pinned)
      with_evidence(controller, nesting, path, model) do |hops|
        first, fallback = slots(model, pinned)
        ok = first == ".body 1" && fallback == ".body 2"
        code = <<~LEAN
          import FinderDispatch
          open FinderDispatch FinderConstant Lookup
          def evidence : List Hop := [#{hops.join(', ')}]
          def methods (id : Nat) : Slot × Slot :=
            if id = 1 then (#{first}, #{fallback}) else (.blocked, .blocked)
          example : acceptsPair (methods 1).1 (methods 1).2 = #{ok} := by decide
        LEAN
        if ok
          code << <<~LEAN
            theorem pinned (chains) (valid : fits evidence chains) :
                walk chains 0 = some 1 ∧ resolve [(methods 1).1, (methods 1).2] = some 1 ∧
                SuperLookup.target [(methods 1).1, (methods 1).2] 0 = some 2 :=
              dispatch valid (by decide) methods (by decide)
          LEAN
        end
        Constructor.verify(code, models: %w[Lookup PartialLookup FinderConstant Super FinderDispatch])
        ok
      end
    end

    def self.checked_sample(controller, routes, node, nesting:, model:, pinned:)
      base, sends = source(node)&.receiver
      return unless base && base.first == :constant && sends.empty?
      return unless standard?(controller, nesting, base.drop(1), model, pinned)
      capture(controller, routes, node)
    end
  end
end

if $PROGRAM_NAME == __FILE__
  rules = VerifiedChanges::FinderDispatch
  puts JSON.pretty_generate(ARGV.map do |root|
    counts = Hash.new(0)
    rules.measure(root) do |node|
      next unless rules.key(node)
      base, sends = rules.source(node)&.receiver
      unless base && base.first == :constant && sends.empty?
        counts[:indirect] += 1
        next
      end
      name = base.drop(1).join("::")
      file = File.join(root, "app/models", "#{name.underscore}.rb")
      counts[File.file?(file) ? :conventional_file : :unknown_file] += 1
    end
    { app: File.basename(root), pending_reads: counts }
  end)
end
