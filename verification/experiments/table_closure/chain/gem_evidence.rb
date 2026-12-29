# frozen_string_literal: true

require_relative "origin_limits"
require_relative "signed_inputs"

module Chain
  class GemEvidence
    def initialize(project)
      @root = File.realpath(File.expand_path("../gems", project))
      @modules = JSON.parse(File.read(File.join(project,".sigfactory/cache/lookup-5.json"))).fetch("modules")
      @indices = {}
      @definitions = {}
    end

    def signature(root,owner)
      index = @indices.fetch(root) do
        entries = SignedInputs.new
        files = Dir.glob(File.join(root,"sig/**/*.rbs"))
        files.each do |path|
          next unless File.realpath(path).start_with?(root + "/")
          entries.read(RBS::Parser.parse_signature(File.read(path)).last)
        end
        @indices[root] = files.empty? ? nil : entries
      end
      return :no_sig unless index
      index.signed?(owner) ? :concrete : :no_match
    rescue RBS::ParsingError
      :parse_error
    end

    def inspect_token(token)
      owner = JSON.parse(token.delete_prefix("external:")).first
      name,singleton,method = owner
      path,line,actual = @modules.dig(name.delete_prefix("::"),singleton ? "own" : "methods",method)
      return unless path&.start_with?("/runbox/gems/") && actual == method
      file = File.join(@root,path.delete_prefix("/runbox/gems/"))
      return unless File.file?(file)
      file = File.realpath(file)
      return unless file.start_with?(@root + "/") && file.include?("/lib/")
      package = file.split("/lib/",2).first
      sig = signature(package,owner)
      nodes = @definitions[file] ||= begin
        tree = Prism.parse_file(file)
        tree.success? ? ResponseRoute.nodes(tree.value).grep(Prism::DefNode) : []
      end
      hit = nodes.select { |node| node.location.start_line == line && node.name.to_s == method }
      [sig, hit.one? ? self.class.shape(hit.first) : :indirect]
    end

    def self.shape(node)
      body = node.body
      return :compound unless body.is_a?(Prism::StatementsNode)
      return :explicit if ResponseRoute.nodes(body).any? { _1.is_a?(Prism::ReturnNode) }
      case body.body.last
      when Prism::CallNode then :send
      when Prism::InstanceVariableReadNode, Prism::LocalVariableReadNode then :read
      when Prism::SelfNode then :self
      else :expression
      end
    end

    def self.groups(data, projects)
      labels = OriginLimits.groups(data,projects)
      labels.zip(projects).map do |row,project|
        scan = new(project)
        row.select { |_,v| v == :other_gem }.keys.to_h do |key|
          [key,scan.inspect_token(key) || [:unavailable,:unavailable]]
        end
      end
    end

    def self.trials(data, groups)
      p signatures: groups.flat_map { _1.values.map(&:first) }.tally
      shapes = groups.map { |row| row.transform_values(&:last) }
      counts = shapes.flat_map(&:values).tally
      p bodies: counts
      rows = counts.keys.to_h do |kind|
        [kind,PaidLimits.measure(OriginLimits.grant(data,shapes,[kind]),nil)]
      end
      direct = counts.keys - %i[indirect unavailable]
      rows[:direct] = PaidLimits.measure(OriginLimits.grant(data,shapes,direct),nil)
      signatures = groups.map { |row| row.transform_values(&:first) }
      rows[:signature] = PaidLimits.measure(OriginLimits.grant(data,signatures,[:concrete]),nil)
      rows
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = Chain::GemEvidence.groups(data,pairs.map(&:last))
  Chain::PaidLimits.report(data, Chain::GemEvidence.trials(data,groups), pairs.map(&:last))
end
