# frozen_string_literal: true

require "prism"
require "set"
require_relative "marker_writer"
require_relative "../transitions"

module Chain
  class MarkerRank
    attr_reader :paths,:counts,:targets,:eligible,:covered

    def initialize
      @counts = Hash.new { |h,k| h[k] = Set.new }
      @covered = Hash.new { |h,k| h[k] = Set.new }
      @eligible = Set.new
      @paths = {}
    end

    def index(root,table,targets)
      @targets = targets
      base = File.join(root,"sig/sigfactory")
      Dir.glob("**/*.rbs",base: base).sort.each do |path|
        text = File.read(File.join(base,path))
        raise "reserved marker" if text.include?("KeystoneTrace")
        MarkerWriter.locations(text).each_key do |key|
          @paths[key] = @paths.key?(key) ? nil : path
        end
      end
      paths.each do |id,path|
        next unless path
        if id.start_with?("p:")
          eligible << id if targets.include?(id)
        elsif (match = /\Al:::(.+?)([#.])(.+)\z/.match(id))
          entry = table.fetch("modules").dig(match[1],match[2]=="." ? "own" : "methods",match[3])
          eligible << id if Array === entry && entry.first.to_s.start_with?("/runbox/gems/") && entry[2] == match[3]
        end
      end
      self
    end

    def pos(node)
      [node.location.start_line,node.location.start_column]
    end

    # Rank by distinct untyped call expressions plus parameter reads.
    # Only follow receiver chains and a preceding unique local assignment
    # in this definition. This is an estimate, not a dominance proof.
    def file(path,tree,data)
      @calls = (data["calls"] || []).group_by do |c|
        [c["start"].values_at("line","column"),c["end"].values_at("line","column"),c["method_name"]]
      end
      @methods = (data["results"] || []).group_by { |r| r["start"].values_at("line","column") }
      tree.breadth_first_search do |node|
        method(path,node) if Prism::DefNode === node && node.body
        false
      end
    end

    def method(path,node)
      result = @methods[pos(node)]
      return unless result&.one?
      desc = result.first
      return unless desc["class_name"]
      key = "#{desc["class_name"]}#{desc["singleton"] ? "." : "#"}#{node.name}"
      parameters = node.parameters&.compact_child_nodes.to_a.filter_map do |p|
        next unless p.respond_to?(:name)
        id = "p:#{key}(#{p.name})"
        [p.name,id] if eligible.include?(id)
      end.to_h
      writes = Hash.new { |h,k| h[k] = [] }
      nodes = []
      visit = lambda do |part|
        next if Prism::DefNode === part || Prism::ClassNode === part || Prism::ModuleNode === part
        nodes << part
        if part.type.to_s.match?(/local_variable_.*(write|target)_node/)
          writes[part.name] << part
        end
        part.compact_child_nodes.each(&visit)
      end
      visit.call(node.body)
      origin = lambda do |n|
        case n
        when Prism::CallNode
          rows = @calls[[pos(n),[n.location.end_line,n.location.end_column],n.name.to_s]]
          next unless rows&.one? && rows.first["return_type"] == "untyped"
          c = rows.first
          decl = c["method_decls"]
          id = "l:#{decl.first}" if c["kind"] == "typed" && decl&.one?
          eligible.include?(id) ? id : origin.call(n.receiver)
        when Prism::LocalVariableReadNode
          stores = writes[n.name]
          next parameters[n.name] if stores.empty?
          w = stores.first
          next unless stores.one? && Prism::LocalVariableWriteNode === w && w.location.end_offset <= n.location.start_offset
          origin.call(w.value)
        end
      end
      nodes.each do |part|
        next unless Prism::CallNode === part || Prism::LocalVariableReadNode === part
        next if Prism::LocalVariableReadNode === part && !parameters.key?(part.name)
        id = origin.call(part)
        next unless id
        counts[id] << [path,part.location.start_offset,part.location.end_offset,part.type]
        covered[id] << "m:#{key}" if targets.include?("m:#{key}")
      end
    end
  end
end
