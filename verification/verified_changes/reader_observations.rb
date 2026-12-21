# frozen_string_literal: true

require_relative "reader_contracts"
require_relative "truthiness"

module VerifiedChanges
  class ReaderObservations < ReaderContracts
    MODELS = (ReaderContracts::MODELS + ["NilGuard", Truthiness::FLOW, "Truthiness", "Negation",
                                       "BooleanObservation", "LiteralObservation",
                                       "ConstantObservation", "ReaderObservation"]).freeze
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
      return :boolean_negation if call.name == :! && !call.arguments && column[:kind] == :boolean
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

    # The nearest lexical class body supplies a candidate only. Runtime
    # constant lookup and generation tracking remain separate obligations.
    def self.constant_candidate(definition, read)
      return unless read.is_a?(Prism::ConstantReadNode)
      tree = definition.fetch(:tree)
      method = definition.fetch(:method)
      owner = tree.statements.body.find do |node|
        node.is_a?(Prism::ClassNode) && node.body.is_a?(Prism::StatementsNode) &&
          node.body.body.any? { |stmt| stmt.is_a?(Prism::DefNode) && stmt.location.start_offset == method.location.start_offset }
      end
      return unless owner
      writes = []
      GeneratedConstructors.walk(owner) do |node, _|
        next unless node.type.to_s.start_with?("constant_") && node.respond_to?(:name) && node.name == read.name
        writes << node if node.type.to_s.end_with?("write_node", "target_node")
      end
      return unless writes.one? && owner.body.body.include?(writes.first)
      write = writes.first
      return unless write.is_a?(Prism::ConstantWriteNode) && write.location.end_offset < method.location.start_offset
      value = write.value
      return unless value.is_a?(Prism::StringNode) && value.frozen?
      text = value.unescaped
      value if text.valid_encoding? && (text.ascii_only? || text.encoding == Encoding::UTF_8)
    end

    def column(owner, name)
      super.tap do |decl|
        next unless decl
        @observations << [decl, @current.node.body.body.last, @current]
      end
    end

    def check(root)
      @observations = []
      inventory = super
      code = +"import BooleanObservation\nimport ConstantObservation\nimport ReaderObservation\nopen ReaderObservation\n"
      counts = Hash.new(0)
      @observations.each_with_index do |(decl, call, definition), i|
        category = self.class.classify(decl, call)
        if category == :constant_lookup && decl[:kind] == :string
          tree = Prism.parse_file(File.join(root, definition.file)).value
          value = self.class.constant_candidate({ tree: tree, method: definition.node }, call.arguments.arguments.first)
          if value
            category = :constant_template
            literal = self.class.literal_term(:text_equality, value)
            code << "def binding#{i} := ConstantObservation.reuse #{literal}\n"
            code << "def comparison#{i} := LiteralObservation.exactResult #{literal}\n"
            code << "def site#{i} := LiteralObservation.fromReader #{literal}\n"
          end
        end
        counts[category] += 1
        if %i[text_equality integer_equality].include?(category)
          literal = self.class.literal_term(category, call.arguments.arguments.first)
          code << "def comparison#{i} := LiteralObservation.exactResult #{literal}\n"
          code << "def retarget#{i} := LiteralObservation.changedTarget #{literal}\n"
          code << "def site#{i} := LiteralObservation.fromReader #{literal}\n"
          next
        end
        if category == :boolean_negation
          code << "def site#{i} := BooleanObservation.checked #{!decl.fetch(:required)}\n"
          code << "def comparison#{i} := BooleanObservation.compareRuns\n"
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
      Constructor.verify(code, models: MODELS)
      inventory.merge(observations: counts,
                      needs: "reader premises and standard Ruby and Active Support predicate dispatch with compatible encodings, plus current constant binding and contents for constant templates")
    end
  end
end

if $PROGRAM_NAME == __FILE__
  abort "Usage: ruby reader_observations.rb APP ..." if ARGV.empty?
  puts JSON.pretty_generate(ARGV.map { VerifiedChanges::ReaderObservations.new.check(_1) })
end
