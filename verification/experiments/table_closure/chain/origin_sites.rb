# frozen_string_literal: true

require_relative "value_lineage"
require_relative "field_lookup"

module Chain
  class OriginSites < Source
    DYNAMIC = Requirements::REFLECTION + %i[method_missing define_method define_singleton_method
      send public_send __send__ instance_variable_set remove_instance_variable]
    def clean?(node)
      node.body.is_a?(Prism::StatementsNode) && ResponseRoute.nodes(node).none? do |part|
        (part != node && Requirements::SCOPES.any? { part.is_a?(_1) }) ||
          part.is_a?(Prism::ReturnNode) || (part.is_a?(Prism::CallNode) && DYNAMIC.include?(part.name))
      end
    end

    def expressions
      sites = {}
      stores = Hash.new { |h,k| h[k] = [] }
      defs.each do |key,nodes|
        nodes.each do |node|
          ok = nodes.one? && clean?(node)
          if ok && key.last != "initialize"
            expr = node.body.body.last
            expr = expr.value if expr.is_a?(Prism::InstanceVariableWriteNode) && !key[1]
            sites[method_id(key)] = [key,expr]
          end
          next if key[1]
          ResponseRoute.nodes(node).each do |part|
            next unless part.type.to_s.start_with?("instance_variable_") && !part.is_a?(Prism::InstanceVariableReadNode)
            stores[field(key,part.name)] << if ok && part.is_a?(Prism::InstanceVariableWriteNode) && node.body.body.include?(part)
                                              [key,part.value]
                                            end
          end
        end
      end
      stores.each { |id,entries| sites[id] = entries.first if entries.one? && entries.first }
      sites
    end

    def self.root?(kind,expr)
      case kind
      when :literal
        Binding::LITERALS.key?(expr.type) || expr.is_a?(Prism::InterpolatedStringNode)
      when :application
        expr.is_a?(Prism::ArrayNode) || expr.is_a?(Prism::HashNode) || simple?(expr)
      when :constructor
        simple?(expr) && expr.name == :new
      when :library,:input
        simple?(expr)
      end
    end

    def self.simple?(expr)
      expr.is_a?(Prism::CallNode) && !expr.block && !expr.safe_navigation? && !expr.attribute_write?
    end

    def self.resolve(roots,links)
      found = roots.dup
      loop do
        before = found.size
        links.each { |id,source| found[id] = found[source] if found.key?(source) }
        return found if found.size == before
      end
    end

    def trace(roles,modules)
      roots = {}
      links = {}
      expressions.each do |id,(key,expr)|
        next unless roles.key?(id) && expr
        kind,source = roles.fetch(id)
        if self.class.root?(kind,expr)
          roots[id] = [expr.location.start_offset,expr.location.end_offset]
        elsif kind == :forward && self.class.simple?(expr) && (!expr.receiver || expr.receiver.is_a?(Prism::SelfNode))
          dest = [*key.take(2),expr.name.to_s]
          next unless method_id(dest) == source && defs.fetch(dest,[]).one?
          _,owner,info = FieldLookup.first(modules,dest)
          next unless owner == dest && info[2] == dest.last && info[1].is_a?(Integer)
          links[id] = source
        end
      end
      [roots,self.class.resolve(roots,links)]
    end

    def self.groups(root,project,row)
      scan = new
      scan.scan(Prism.parse(Input.read(root)).value)
      origins = OriginLimits.groups([row],[project]).first
      roles = ValueLineage.groups(row,origins)
      modules = JSON.parse(File.read(File.join(project,".sigfactory/cache/lookup-5.json"))).fetch("modules")
      scan.trace(roles,modules)
    end

    def self.report(groups)
      sizes = groups.flat_map { |_,found| found.values.tally.values }.sort.reverse
      p direct: groups.sum { |roots,_| roots.size }, reached: sizes.sum, sites: sizes.size, histogram: sizes.tally
      p [10,50,100].to_h { |k| [k,sizes.take(k).sum] }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = pairs.map.with_index { |pair,i| Chain::OriginSites.groups(*pair,data[i]) }
  Chain::OriginSites.report(groups)
end
