# frozen_string_literal: true

require_relative "direct_reader"

module VerifiedChanges
  class ReaderTransforms < DirectReader
    OPS = %i[! present? blank? nil? presence == != to_s to_i strip upcase downcase length size empty?].freeze

    def expression(name)
      return unless arity(name).zero?
      body = methods_by_name.fetch(name).body
      return unless body.is_a?(Prism::StatementsNode) && body.body.one?
      node = body.body.first
      if node.is_a?(Prism::ReturnNode)
        return unless node.arguments&.arguments&.one?
        node = node.arguments.arguments.first
      end
      return unless node.is_a?(Prism::CallNode) && !node.block && !node.safe_navigation?
      field = node.receiver
      return unless field.is_a?(Prism::CallNode) && !field.arguments && !field.block && !field.safe_navigation?
      return if field.receiver && !field.receiver.is_a?(Prism::SelfNode)
      return if methods_by_name.key?(field.name)
      [field.name, node]
    rescue Unknown
      nil
    end

    def self.rewrite(node, column)
      return unless %i[integer bigint datetime].include?(column.fetch(:kind))
      return unless %i[blank? present?].include?(node.name) && !node.arguments
      receiver = node.receiver.slice
      negate = node.name == :present?
      replacement = "#{negate ? '!' : ''}#{receiver}.nil?"
      tree = Prism.parse(replacement)
      return unless tree.success? && tree.value.statements.body.one?
      check = tree.value.statements.body.first
      if negate
        return unless check.is_a?(Prism::CallNode) && check.name == :! && !check.arguments && !check.block
        check = check.receiver
      end
      return unless check.is_a?(Prism::CallNode) && check.name == :nil? && !check.safe_navigation? &&
                    !check.block && !check.arguments && check.receiver&.slice == receiver
      replacement
    end

    def self.verify(candidates)
      return 0 if candidates.empty?
      code = +"import PresenceRewrite\n"
      candidates.each_with_index do |(column, name), i|
        q = { present?: :present, blank?: :blank }.fetch(name)
        nullable = !column.fetch(:required)
        if column.fetch(:kind) == :datetime
          code << "def candidate#{i} := PresenceRewrite.temporal .#{q} #{nullable}\n"
        else
          code << "def candidate#{i} := PresenceRewrite.integral .#{q} ⟨.integer, some #{nullable}⟩ rfl\n"
        end
      end
      Constructor.verify(code, models: ReaderContracts::MODELS + %w[ReaderObservation PresenceRewrite])
      candidates.size
    end

    def self.each_transform(root)
      graph = ReceiverOrigins.new
      graph.declarations(root)
      graph.index(root)
      Dir.glob("{app,lib}/**/*.rb", base: root).sort.each do |file|
        begin
          source = new(File.read(File.join(root, file)), partial: true)
        rescue Unknown
          next
        end
        source.methods_by_name.each_key do |name|
          field, node = source.expression(name)
          next unless field && graph.origins(source.owner.to_s, false, field) == [:column]
          column = graph.column(source.owner.to_s, field)
          yield column, node, file, source, name
        end
      end
    end

    def self.scan(root)
      counts = Hash.new(0)
      candidates = []
      each_transform(root) do |column, node|
        candidates << [column, node.name] if rewrite(node, column)
        op = OPS.include?(node.name) ? node.name : :other
        counts[[column[:kind], op, node.arguments&.arguments&.size || 0].join("/")] += 1
      end
      { app: File.basename(root), counts: counts, conditional_rewrites: verify(candidates) }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  puts JSON.pretty_generate(ARGV.map { VerifiedChanges::ReaderTransforms.scan(_1) })
end
