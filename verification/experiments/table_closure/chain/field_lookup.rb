# frozen_string_literal: true

require_relative "field_routes"

module Chain
  class FieldLookup < FieldRoutes
    def self.first(modules, dest)
      owner, singleton, name = dest
      chain = modules.dig(owner.delete_prefix("::"), singleton ? "itself" : "objects")
      return [:no_chain] unless chain&.any?
      chain.each do |entry|
        eigen = entry.start_with?("<") && entry.end_with?(">")
        scope = eigen ? entry[1...-1] : entry
        methods = modules.dig(scope, eigen ? "own" : "methods")
        return [:gap] unless methods
        next unless methods.key?(name)
        info = methods.fetch(name)
        return [:opaque] unless info.is_a?(Array) && info.first.is_a?(String)
        kind = case info.first
               when %r{/gems/} then :gem
               when %r{/app/} then :app
               else :other
               end
        return [kind, ["::#{scope}", eigen, name], info]
      end
      [:missing]
    end

    def local_body(owner, info)
      path, line, name = info
      return unless @files && name == owner.last
      file = @files[path]
      return unless file
      @parsed[file] ||= begin
        tree = Prism.parse_file(file)
        scan = Source.new
        scan.scan(tree.value) if tree.success?
        scan.defs
      end
      bodies = @parsed[file].fetch(owner, [])
      bodies.first if bodies.one? && bodies.first.location.start_line == line
    end

    def index_files(root, project)
      root = File.realpath(root)
      @parsed = {}
      @files = {}
      Dir.glob("**/*.rb", base: root).each do |relative|
        file = File.join(root, relative)
        next unless File.file?(file) && File.realpath(file).start_with?("#{root}/")
        @files["/runbox/#{File.basename(project)}/#{relative}"] = file
      end
    end

    def record(node, arg, kind)
      super
      return unless @routes.last[1] == :outside
      dest = origin(node, @key)
      status, owner, info = FieldLookup.first(@modules, dest)
      if owner && (body = local_body(owner, info))
        binding = body.parameters && Binding.match(body.parameters, node)
        match = binding.find { |_, (k, v)| k == :actual && v.equal?(arg) } if binding.is_a?(Hash)
        status = if !match
                   :shape
                 elsif defs.key?(owner) && defs[owner].one?
                   :linked
                 else
                   :beyond
                 end
      end
      @hits << [status, owner, info, field(@key, arg.name), node.name, match && parameter_id(owner, match.first)]
    end

    def measure_lookup(modules)
      @modules = modules
      @hits = []
      report
      yield @hits if block_given?
      @hits.group_by(&:first).transform_values do |rows|
        { count: rows.size, entries: rows.filter_map { _1[1] }.uniq.size,
          fields: rows.map { _1[3] }.uniq.size, names: rows.map { _1[4] }.uniq.size, slots: rows.filter_map(&:last).uniq.size }
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  scan = Chain::FieldLookup.new.initialize_mode([:branch, :short_circuit])
  scan.scan(Prism.parse(Input.read(ARGV.first)).value)
  modules = JSON.parse(File.read(File.join(ARGV.last, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
  scan.index_files(ARGV.first, ARGV.last)
  p scan.measure_lookup(modules)
end
