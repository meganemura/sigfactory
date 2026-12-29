# frozen_string_literal: true

require_relative "writer_routes"

module Chain
  class WriterLookup < WriterRoutes
    def self.intersection(index, names)
      sets = names.map { index.fetch(_1) }
      common = sets.reduce(:&)
      minimum = (1..sets.size).find do |n|
        sets.combination(n).any? { |xs| xs.reduce(:&) == common }
      end
      [common, minimum]
    end

    def inspect_routes(reference, modules)
      counts = Hash.new(0)
      audit(reference) do |routes, index|
        grouped = routes.select { _1.first == :unknown }.group_by { _1[2] }
        grouped.keys.each do |id|
          next unless id.start_with?("p:")
          inputs = graph.rows.fetch(id, []).map(&:source).uniq
          next unless inputs.one? && grouped.key?(inputs.first) && inputs.first.start_with?("v:")
          grouped[inputs.first].concat(grouped.delete(id))
        end
        classes = modules.select { |_, info| info["class"] }
        names = grouped.values.flatten(1).map { _1[3].to_s }.uniq
        lookup = names.to_h do |name|
          owners = classes.filter_map do |klass, info|
            "::#{klass}" if info.fetch("objects", []).any? { modules.dig(_1, "methods", name) }
          end
          [name, owners.to_set]
        end
        constraints = []
        grouped.each_value do |uses|
          requirements = uses.map { _1[3].to_s }.uniq
          declared = requirements.map { index.fetch(_1) | @attributes[_1] }.reduce(:&)
          found, n = WriterLookup.intersection(lookup, requirements)
          constraints << [requirements, found]
          counts[:fragile] += 1 if requirements.any? do |name|
            rest = requirements - [name]
            rest.empty? || rest.map { lookup.fetch(_1) }.reduce(:&) != found
          end
          counts[:checks] += n
          counts[:classes] = classes.size
          counts[:requirements] += requirements.size
          counts[:lost] += (declared - found.to_a).size
          counts[:additional] += (found.to_a - declared).size
          status = found.empty? ? :missing : (found.one? ? :single : :many)
          counts[status] += 1
          counts[:"#{status}_sites"] += uses.size
          counts[:single_name] += requirements.count { lookup.fetch(_1).one? }
        end
        counts[:shared] = (0..names.size).find do |n|
          names.combination(n).any? do |subset|
            constraints.all? do |required, expected|
              (required & subset).map { lookup.fetch(_1) }.reduce(:&) == expected
            end
          end
        end
      end
      counts
    end
  end
end

if $PROGRAM_NAME == __FILE__
  scan = Chain::WriterLookup.new.initialize_mode([:branch, :short_circuit])
  scan.scan(Prism.parse(Input.read(ARGV.first)).value)
  modules = JSON.parse(File.read(File.join(ARGV.last, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
  p scan.inspect_routes(inventory(ARGV.last), modules)
end
