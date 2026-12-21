# frozen_string_literal: true

require_relative "reader_contracts"

module VerifiedChanges
  class ReaderObservations < ReaderContracts
    QUERIES = { present?: :present, blank?: :blank }.freeze

    def self.classify(column, call)
      return :unsupported unless call.is_a?(Prism::CallNode) && !call.safe_navigation? && !call.block
      reader = call.receiver
      return :unsupported unless reader.is_a?(Prism::CallNode) && !reader.safe_navigation? &&
                                 !reader.arguments && !reader.block
      return :value_comparison if call.name == :==
      return :boolean_negation if call.name == :! && column[:kind] == :boolean
      return :unsupported unless QUERIES.key?(call.name) && !call.arguments

      case column.fetch(:kind)
      when :datetime then :temporal
      when :integer, :bigint then :integral
      else :unsupported
      end
    end

    def column(owner, name)
      super.tap do |decl|
        next unless decl
        @observations << [decl, @current.node.body.body.last]
      end
    end

    def check(root)
      @observations = []
      inventory = super
      code = +"import ReaderObservation\nopen ReaderObservation\n"
      counts = Hash.new(0)
      @observations.each_with_index do |(decl, call), i|
        category = self.class.classify(decl, call)
        counts[category] += 1
        next unless %i[temporal integral].include?(category)
        query = ".#{QUERIES.fetch(call.name)}"
        nullable = !decl.fetch(:required)
        if category == :temporal
          code << "def site#{i} := temporal #{query} #{nullable}\n"
          code << "def comparison#{i} := preserved #{query}\n"
        else
          code << "def site#{i} := integral #{query} ⟨.integer, some #{nullable}⟩ rfl\n"
        end
      end
      Constructor.verify(code, models: ReaderContracts::MODELS + ["ReaderObservation"])
      inventory.merge(observations: counts,
                      needs: "reader premises and standard Active Support predicate dispatch")
    end
  end
end

if $PROGRAM_NAME == __FILE__
  abort "Usage: ruby reader_observations.rb APP ..." if ARGV.empty?
  puts JSON.pretty_generate(ARGV.map { VerifiedChanges::ReaderObservations.new.check(_1) })
end
