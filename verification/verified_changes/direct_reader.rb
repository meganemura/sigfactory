# frozen_string_literal: true

require_relative "shared_reader"

module VerifiedChanges
  class DirectReader < BehavioralDiff
    def field(name)
      raise Unknown, "expected zero arguments" unless arity(name).zero?
      body = methods_by_name.fetch(name).body
      raise Unknown, "expected one statement" unless body.is_a?(Prism::StatementsNode) && body.body.one?
      call = body.body.first
      if call.is_a?(Prism::ReturnNode)
        args = call.arguments&.arguments
        raise Unknown, "expected one return value" unless args&.one?
        call = args.first
      end
      unless call.is_a?(Prism::CallNode) && !call.arguments && !call.block && !call.safe_navigation? &&
             (!call.receiver || call.receiver.is_a?(Prism::SelfNode)) && !methods_by_name.key?(call.name)
        raise Unknown, "expected plain generated reader"
      end
      call.name
    end

    def reads?(name, selector)
      field(name) == selector
    rescue Unknown
      false
    end

    def self.templates(columns)
      code = +"import SharedReader\nopen GeneratedReader\n"
      columns.each_with_index do |col, i|
        raise Unknown, "unsupported column" unless col.fetch(:kind) == :string
        required = col.fetch(:required)
        code << <<~LEAN
          def field#{i} : Columns.Decl := ⟨.string, #{required ? "some false" : "none"}⟩
          example : output field#{i} = ⟨true, false, #{!required}, false⟩ := by decide
          def proof#{i} (reader : Nat) := SharedReader.direct reader field#{i}
        LEAN
      end
      Constructor.verify(code, models: ReaderContracts::MODELS + %w[BehavioralDiff SharedReader]) unless columns.empty?
      columns.size
    end

    def self.check(before, after, name, column)
      a, b = [before, after].map { new(_1, partial: true) }
      raise Unknown, "owner changed" unless a.owner == b.owner && a.kind == b.kind
      field = a.field(name)
      raise Unknown, "reader changed" unless field == b.field(name)
      templates([column])
      { status: :conditional, field: field, review: "Confirm same schema, loaded cell, reader identity, lookup and context" }
    rescue Unknown => e
      { status: :unknown, review: e.message }
    end
  end
end
