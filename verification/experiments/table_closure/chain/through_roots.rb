# frozen_string_literal: true

require_relative "through_uses"

module Chain
  class ThroughRoots < ThroughUses
    def self.generated(node, modules)
      return unless node.is_a?(Prism::CallNode) && !node.block && !node.arguments && !node.safe_navigation?
      return unless node.receiver.is_a?(Prism::ConstantReadNode)
      owner = node.receiver.slice
      return unless modules.dig(owner, "objects")&.include?("ActiveSupport::CurrentAttributes")
      [true, false].each do |singleton|
        kind, target, info = FieldLookup.first(modules, [owner, singleton, node.name.to_s])
        return unless kind == :gem && info[0].end_with?("/active_support/current_attributes.rb") &&
                      info[2] == node.name.to_s && (!singleton || target.first == "::#{owner}")
      end
      [owner, node.name]
    end

    def self.candidates(names, modules)
      lookup = Relation.new(modules)
      modules.filter_map do |klass, info|
        next unless info["class"] && klass.match?(/\A[A-Z]\w*(?:::[A-Z]\w*)*\z/)
        klass if names.all? do |name|
          owner = lookup.lookup(info["objects"], name)
          owner && !modules.dig(owner, "methods", name).nil?
        end
      end
    end

    def roots(links, modules, reference)
      groups = Hash.new { |h, k| h[k] = [] }
      reasons = []
      uses(links, reference) do |origin, _, token, node, parent|
        next unless origin == :unresolved
        receiver = node.receiver
        if (producer = ThroughRoots.generated(receiver, modules))
          groups[producer] << [token.last, parent.is_a?(Prism::CallNode) && parent.receiver == node ? parent.name : nil]
          reasons << :generated
        else
          reasons << (receiver&.type || :implicit)
        end
      end
      results = groups.map do |_, sites|
        names = sites.map(&:first).uniq
        domain = ThroughRoots.candidates(names, modules)
        models = domain.select { modules.dig(_1, "objects")&.include?("ActiveRecord::Base") }
        compatible = models.select { |klass| names.all? { links.key?([klass, _1]) } }
        single = names.map { |name| ThroughRoots.candidates([name], modules).size }
        { sites: sites.size, messages: names.size, single: single.sort, named: domain.size,
          models: models.size, through: compatible.size,
          finders: sites.count { |_, op| %i[find find_by find_by! last first].include?(op) } }
      end
      { unresolved: reasons.tally, groups: results }
    end
  end
end
if $PROGRAM_NAME == __FILE__
  ARGV.each_slice(2) do |root, project|
    tree = Prism.parse(Input.read(root)).value
    modules = JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
    file = File.join(root, "config/initializers/inflections.rb")
    rules = File.file?(file) ? Chain::ThroughChain.inflections(Prism.parse_file(file).value) : {}
    links = {}
    Chain::ThroughChain.new(tree, modules, rules).summary { |o, k, t| links[[o, k]] = t if t.is_a?(String) }
    scan = Chain::ThroughRoots.new.initialize_mode([:branch, :short_circuit])
    scan.scan(tree)
    p scan.roots(links, modules, inventory(project))
  end
end
