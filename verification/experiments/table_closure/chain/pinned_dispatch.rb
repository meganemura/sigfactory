# frozen_string_literal: true

require_relative "call_shapes"
require_relative "cached_receivers"

module Chain
  class PinnedDispatch
    def initialize(root,project)
      @root = File.realpath(File.expand_path("../gems",project))
      @lock = File.read(File.join(root,"Gemfile.lock"))
      @modules = JSON.parse(File.read(File.join(project,".sigfactory/cache/lookup-5.json"))).fetch("modules")
      @cache = {}
    end

    def self.pinned?(path,lock)
      if (match = path.match(%r{/bundler/gems/[^/]+-([0-9a-f]{12,40})/}))
        lock.lines.any? { |line| line.strip.start_with?("revision: #{match[1]}") }
      elsif (match = path.match(%r{/gems/([^/]+?)-([0-9][^/]*)/lib/}))
        lock.lines.any? { |line| line.chomp == "    #{match[1]} (#{match[2]})" }
      else
        false
      end
    end

    def body(owner,info)
      path,line,original = info
      return unless path.start_with?("/runbox/gems/") && original == owner.last && self.class.pinned?(path,@lock)
      file = File.realpath(File.join(@root,path.delete_prefix("/runbox/gems/")))
      return unless file.start_with?(@root + "/")
      defs = @cache[file] ||= begin
        tree = Prism.parse_file(file)
        scan = Source.new
        scan.scan(tree.value) if tree.success?
        scan.defs
      end
      nodes = defs.fetch(owner,[])
      nodes.first if nodes.one? && nodes.first.location.start_line == line
    rescue SystemCallError
      nil
    end

    def inspect_call(classes,call)
      return :unknown unless call && classes.one? && !classes.include?(:unknown)
      _,owner,info = FieldLookup.first(@modules,["::#{classes.first}",false,call.name.to_s])
      return :opaque unless owner && info[2] == owner.last
      node = body(owner,info)
      return :unmatched unless node
      matched = accepts?(node.parameters,call)
      matched ? :matched : :shape
    end

    def accepts?(params,call)
      params ? Binding.match(params,call).is_a?(Hash) : CallShapes.arity(call) == 0
    end

    def self.groups(root,project,row,run,scan)
      reader = new(root,project)
      graph,ids,_,fees = row
      ids.grep_v(/^m:.*#initialize$/).filter_map do |id|
        gates = graph.rows.fetch(id,[]).count { |edge| fees.include?(edge.source) }
        next if gates.zero?
        states = run[5].fetch(id,[]).flat_map do |request|
          calls = scan.call_sites(request)
          request.last.each_index.map { |j| j.zero? ? reader.inspect_call(scan.flow(request),calls&.first) : :unknown }
        end
        states.concat(Array.new(gates - states.size,:unknown))
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs,scans = pairs.map { Chain::CallShapes.collect_flow(*_1) }.transpose
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  rows = pairs.flat_map.with_index { |pair,i| Chain::PinnedDispatch.groups(*pair,data[i],runs[i],scans[i]) }
  p steps: rows.flatten.tally, rows: rows.size, matched: rows.count { |r| r.all?(:matched) }
end
