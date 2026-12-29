# frozen_string_literal: true

require_relative "terminal_proposals"
require_relative "joint_definitions"
require_relative "boolean_exits"

module Chain
  class PredicateWitnesses
    def initialize(table,root,gems)
      @dirs = {"app"=>root,"gems"=>gems}
      @index = Hash.new { |h,k| h[k] = Set.new }
      table.each_value do |entry|
        %w[methods own].each do |side|
          entry.fetch(side,{}).each { |name,info| @index[name] << info }
        end
      end
      @files = {}
    end

    def self.shape(node)
      leaves = BooleanExits.exits(node)
      return :unknown if leaves.empty?
      forms = leaves.map { |leaf| BooleanExits.form(leaf) }.uniq
      return :literal if forms.include?(:literal)
      return :nil_path if forms.include?(:nil)
      forms == [:boolean] ? :boolean : :unknown
    end

    def body(info,name)
      return unless Array === info && info[2] == name
      path,line = info
      match = %r{\A/runbox/(app|gems)/(.+)\z}.match(path)
      return unless match
      root = @dirs.fetch(match[1])
      file = File.join(root,match[2])
      return unless File.file?(file) && File.realpath(file).start_with?(File.realpath(root)+"/")
      index = @files[file] ||= begin
        tree = Prism.parse_file(file)
        nodes = tree.success? ? ResponseRoute.nodes(tree.value).grep(Prism::DefNode) : []
        nodes.group_by { |n| [n.name.to_s,n.location.start_line] }
      end
      defs = index.fetch([name,line],[])
      defs.first if defs.one?
    end

    def inspect_name(name)
      entries = @index[name].to_a
      shapes = entries.map do |info|
        node = body(info,name)
        node ? self.class.shape(node) : :unknown
      end
      risk = %i[literal nil_path unknown boolean].find { |s| shapes.include?(s) } || :unknown
      [JointDefinitions.status(entries,name),risk]
    end

    def self.report(data,runs,projects,readers)
      ResultObligations.report(data,projects) do |conversions,_|
        groups = Hash.new { |h,k| h[k] = Set.new }
        counts = Hash.new(0)
        cache = {}
        conversions.each do |(i,_,id,j),targets|
          edge = data[i].first.rows.fetch(id).fetch(j)
          name = TerminalProposals.terminal(edge,runs[i][5].fetch(id,[]))
          next unless TerminalProposals.proposal(name) == :boolean
          status,risk = cache[[i,name]] ||= readers[i].inspect_name(name)
          family = name.end_with?("?") ? :predicate : name == "!" ? :negation : :comparison
          [family,status,risk,[family,risk]].each do |label|
            groups[label].merge(targets)
            counts[label] += 1
          end
        end
        masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
        groups.each { |k,v| p [k,counts[k],CohortCurve.counts(v,masks)] }
        yield cache if block_given?
      end
    end
  end
end
