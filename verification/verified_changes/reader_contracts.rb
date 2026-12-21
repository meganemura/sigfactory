# frozen_string_literal: true

require_relative "receiver_origins"

module VerifiedChanges
  class ReaderContracts < ReceiverOrigins
    MODELS = MethodInputs::MODELS + %w[PartialLookup Show Columns GeneratedReader ScalarReader]
    KINDS = { string: :string, integer: :integer, bigint: :integer }.freeze

    def column(owner, name)
      super.tap { |decl| @columns << decl if decl }
    end

    # Specialize only the schema. The caller still owes a reviewed field
    # identity, lookup evidence, and an unchanged conforming row.
    def self.templates(columns)
      code = +"import ScalarReader\nopen GeneratedReader\n"
      counts = Hash.new(0)
      columns.each_with_index do |column, i|
        scalar = column.fetch(:kind)
        if %i[datetime boolean].include?(scalar)
          required = column.fetch(:required)
          type = scalar == :boolean ? "bool" : "Time | ActiveSupport::TimeWithZone"
          type = "(#{type})" if !required && scalar == :datetime
          counts[required ? type : "#{type}?"] += 1
          code << "def template#{i} := ScalarReader.checked .#{scalar} #{!required}\n"
          next
        end
        kind = KINDS[scalar]
        unless kind
          counts[:unsupported_kind] += 1
          next
        end
        required = column.fetch(:required)
        type = kind == :string ? "String" : "Integer"
        counts[required ? type : "#{type}?"] += 1
        arg = required ? "some false" : "none"
        code << <<~LEAN
          def decl#{i} : Columns.Decl := ⟨.#{kind}, #{arg}⟩
          example : output decl#{i} = ⟨#{kind == :string}, #{kind == :integer}, #{!required}, false⟩ := by decide
          def template#{i} (reader : Nat) := checked reader decl#{i}
        LEAN
      end
      Constructor.verify(code, models: MODELS)
      counts
    end

    def check(root)
      @columns = []
      inventory = super
      inventory.merge(column_kinds: @columns.map { _1.fetch(:kind) }.tally,
                      conditional_templates: self.class.templates(@columns),
                      missing_evidence: "table mapping, reader identity, lookup prefix, unchanged loaded cell and adapter normalization")
    end
  end
end

if $PROGRAM_NAME == __FILE__
  abort "Usage: ruby reader_contracts.rb APP ..." if ARGV.empty?
  puts JSON.pretty_generate(ARGV.map { VerifiedChanges::ReaderContracts.new.check(_1) })
end
