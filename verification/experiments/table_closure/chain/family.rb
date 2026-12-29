# frozen_string_literal: true

require_relative "source"

module Chain
  # A conditional intervention. Every reachable implementation must be
  # included, even when the receiver has no unique class.
  class Family < Source
    attr_reader :sites

    def build
      @sites = []
      @families = defs.keys.reject { |_, singleton, name| singleton || name == "initialize" }
                      .group_by(&:last)
      super
    end

    def edge(target, kind, key, expr, requires = [])
      return super unless expr.is_a?(Prism::CallNode) && !origin(expr, key) &&
                          !expr.safe_navigation? && !expr.block && !expr.attribute_write?
      candidates = @families.fetch(expr.name.to_s, [])
      args = expr.arguments&.arguments || []
      if @enabled.include?(:arity) && args.none? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::KeywordHashNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }
        candidates = candidates.reject do |dest|
          defs.fetch(dest).all? do |node|
            params = node.parameters
            params ? (params.compact_child_nodes == params.requireds && params.requireds.size != args.size) : !args.empty?
          end
        end
      end
      @sites << [target, expr.location.start_line, candidates.size, expr.receiver.type]
      return super if candidates.empty?
      candidates.each do |dest|
        graph.add(target, kind, source: method_id(dest), requires: requires + [:family_coverage, :lexical_self])
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  require_relative "trial"
  root, project, output, mode = ARGV
  tree = Prism.parse(Input.read(root)).value
  reference = inventory(project)
  before, after = [Chain::Source, Chain::Family].map do |klass|
    scan = klass.new.initialize_mode(mode == "arity" ? [:branch, :short_circuit, :arity] : [:branch, :short_circuit])
    scan.scan(tree)
    [scan, Chain::Trial.new(scan.build, reference)]
  end
  scan, trial = after
  old = before.last
  fresh = trial.base.reject { |id, _| old.base.key?(id) }
  raise "Lost answer" unless old.base.all? { |id, a| trial.base[id] == a }
  blocked = old.hide.select { |_, row| row.first.include?(:receiver) }
  hidden = trial.hide.slice(*blocked.keys)
  p sites: scan.sites.size, bodies: scan.sites.map { [2, _1[2]].min }.tally,
    missing: scan.sites.select { _1[2].zero? }.map(&:last).tally
  p gained: fresh.size, hidden: hidden.values.flat_map(&:first).tally,
    before: old.give.values.sum(&:size), after: trial.give.values.sum(&:size)
  File.open(output, File::WRONLY | File::CREAT | File::EXCL, 0600) do |f|
    f.puts JSON.generate(sites: scan.sites, fresh: fresh, hidden: hidden)
  end
end
