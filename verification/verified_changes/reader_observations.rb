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
      if call.name == :==
        args = call.arguments&.arguments
        return :unsupported unless args&.one?
        rhs = args.first
        return :constant_lookup if rhs.is_a?(Prism::ConstantReadNode) || rhs.is_a?(Prism::ConstantPathNode)
        return :integer_equality if %i[integer bigint].include?(column[:kind]) && rhs.is_a?(Prism::IntegerNode)
        if column[:kind] == :string && rhs.is_a?(Prism::StringNode)
          text = rhs.unescaped
          return :text_equality if text.valid_encoding? && (text.ascii_only? || text.encoding == Encoding::UTF_8)
        end
        return :unsupported
      end
      return :boolean_negation if call.name == :! && column[:kind] == :boolean
      return :unsupported unless QUERIES.key?(call.name) && !call.arguments

      case column.fetch(:kind)
      when :datetime then :temporal
      when :integer, :bigint then :integral
      else :unsupported
      end
    end

    def self.literal_term(category, node)
      return "(#{node.value} : Int)" if category == :integer_equality

      # Keep source text out of generated Lean syntax.
      chars = node.unescaped.codepoints.map { |cp| "Char.ofNat #{cp}" }
      "(String.ofList [#{chars.join(', ')}])"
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
      code = +"import LiteralObservation\nimport ReaderObservation\nopen ReaderObservation\n"
      counts = Hash.new(0)
      @observations.each_with_index do |(decl, call), i|
        category = self.class.classify(decl, call)
        counts[category] += 1
        if %i[text_equality integer_equality].include?(category)
          literal = self.class.literal_term(category, call.arguments.arguments.first)
          code << "def comparison#{i} := LiteralObservation.exactResult #{literal}\n"
          code << "def retarget#{i} := LiteralObservation.changedTarget #{literal}\n"
          code << "def site#{i} := LiteralObservation.fromReader #{literal}\n"
          next
        end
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
      Constructor.verify(code, models: ReaderContracts::MODELS + %w[LiteralObservation ReaderObservation])
      inventory.merge(observations: counts,
                      needs: "reader premises and standard Ruby and Active Support predicate dispatch with compatible encodings")
    end
  end
end

if $PROGRAM_NAME == __FILE__
  abort "Usage: ruby reader_observations.rb APP ..." if ARGV.empty?
  puts JSON.pretty_generate(ARGV.map { VerifiedChanges::ReaderObservations.new.check(_1) })
end
