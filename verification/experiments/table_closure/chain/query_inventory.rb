# frozen_string_literal: true

require_relative "store_origin"

module Chain
  class QueryInventory < StoreOrigin
    def self.receiver(call)
      case call.receiver
      when nil then :implicit
      when Prism::ConstantReadNode, Prism::ConstantPathNode then :constant
      when Prism::CallNode then :call
      else :variable
      end
    end

    def survey(tree, modules, reference)
      scan(tree)
      build
      fields = graph.rows.keys.grep(/^v:/)
      accepted = origins(modules, fields)
      queries = ResponseRoute.nodes(tree).grep(Prism::CallNode).select { _1.name == :find_by }
      candidates = Hash.new { |h, k| h[k] = [] }
      defs.each do |key, bodies|
        next unless bodies.one? && !key[1]
        method = bodies.first
        nodes = ResponseRoute.nodes(method)
        nodes.grep(Prism::InstanceVariableWriteNode).each do |write|
          id = field(key, write.name)
          next unless graph.rows.key?(id)
          candidates[id] << origin_of(write.value, method, nodes, modules)
        end
      end
      rejected = candidates.reject { |id, values| accepted.key?(id) || values.compact.empty? }
      failures = rejected.values.map do |values|
        if values.include?(nil)
          :uncovered
        elsif values.map(&:last).uniq.size > 1
          :different_models
        else
          :scope_or_count
        end
      end
      { fields: fields.size, written: fields.count { |id| graph.rows[id].any? { _1.stop != :no_visible_write } },
        queries: queries.map { |q| find_type(q, modules) ? :matched : QueryInventory.receiver(q) }.tally,
        candidates: accepted.values.map(&:first).tally, failures: failures.tally,
        checks: accepted.map { |id, (_, tag)| reference.dig(id, 0) == :typed ?
          (reference[id][1] == tag ? :equal : :different) : :unchecked }.tally }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  root, project = ARGV
  scan = Chain::QueryInventory.new.initialize_mode([:branch, :short_circuit])
  modules = JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
  p scan.survey(Prism.parse(Input.read(root)).value, modules, inventory(project))
end
