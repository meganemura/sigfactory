# frozen_string_literal: true

require_relative "receiver_flow"
require_relative "gem_evidence"

module Chain
  class CachedReceivers < GemEvidence
    READERS = {
      ["::ActiveModel::Validations",false,"errors"] => ["@errors","ActiveModel::Errors"],
      ["::ActionController::StrongParameters",false,"params"] => ["@_params","ActionController::Parameters"]
    }.freeze

    def self.shape(node)
      body = node.body
      return unless body.is_a?(Prism::StatementsNode) && body.body.one?
      write = body.body.first
      return unless write.is_a?(Prism::InstanceVariableOrWriteNode)
      rhs = write.value
      if rhs.is_a?(Prism::BeginNode)
        return if rhs.rescue_clause || rhs.ensure_clause || rhs.else_clause
        rhs = rhs.statements&.body&.last
      end
      return unless rhs.is_a?(Prism::CallNode) && rhs.name == :new && !rhs.block && !rhs.safe_navigation?
      return unless rhs.receiver.is_a?(Prism::ConstantReadNode)
      [write.name.to_s,rhs.receiver.name.to_s]
    end

    def candidates(token)
      return unless token&.start_with?("external:")
      owner = JSON.parse(token.delete_prefix("external:")).first
      field,klass = READERS[owner]
      return unless klass && @modules.key?(klass)
      return unless inspect_token(token)&.last == [field,klass.split("::").last]
      Set[klass,:unknown]
    end

    def self.groups(project,row,run)
      reader = new(project)
      cache = {}
      requests = run[5].values.flatten(1)
      requests.map(&:first).uniq.each { |slot| cache[slot] = reader.candidates(slot) }
      p requests.filter_map { |r| cache[r.first]&.first }.tally
      [false,true].map do |optimistic|
        ReceiverFlow.groups(project,row,run) do |request|
          classes = cache[request.first]
          next ReceiverFlow.root(request) unless classes
          optimistic ? classes - [:unknown] : classes
        end
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = pairs.map.with_index { |pair,i| Chain::CachedReceivers.groups(pair.last,data[i],runs[i]) }
  groups.transpose.each { |rows| Chain::ReceiverFlow.report(rows) }
end
