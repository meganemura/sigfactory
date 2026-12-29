# frozen_string_literal: true

require_relative "gem_inputs"

module Chain
  class Generators < GemInputs
    def self.shape(text, line)
      parsed = Prism.parse(text)
      return [:unknown] unless parsed.success?
      calls = ResponseRoute.nodes(parsed.value).grep(Prism::CallNode).select { _1.location.start_line == line }
      delegate = calls.find { _1.name == :delegate }
      return [:delegate, delegate.slice] if delegate
      block = calls.filter_map { _1.block if _1.block.is_a?(Prism::BlockNode) }.uniq
      return [:unknown] unless block.one? && block.first.body
      body = block.first.body
      sends = ResponseRoute.nodes(body).grep(Prism::CallNode).map(&:name)
      role = if sends.include?(:_exec_scope)
               :scope
             elsif %i[last pop to_h call].all? { sends.include?(_1) }
               :options
             else
               :unknown
             end
      [role, body.slice, block.first.parameters&.slice]
    end

    def self.position(node, arg)
      args = node.arguments.arguments
      return :dynamic if args.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }
      return :keyword unless args.include?(arg)
      args.last.equal?(arg) ? :last : :earlier
    end

    def record(node, arg, kind)
      n = @counts[:no_exact_def]
      super
      return if @counts[:no_exact_def] == n
      info = @hits.last[2]
      path, line = info
      file = File.join(@root, path.delete_prefix("/runbox/gems/"))
      shape = @shapes[[file, line]] ||= Generators.shape(@sources.fetch(file).first, line)
      @sites << [shape, Generators.position(node, arg), field(@key, arg.name), node.name]
    end

    def survey(modules, gems)
      @shapes = {}
      @sites = []
      run(modules, gems)
      yield @sites if block_given?
      @sites.group_by { _1.first.first }.transform_values do |rows|
        { positions: rows.map { _1[1] }.tally, names: rows.map(&:last).uniq.size,
          fields: rows.map { _1[2] }.uniq.size, shapes: rows.map(&:first).uniq.size }
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  shapes = []
  ARGV.each_slice(3) do |root, project, gems|
    scan = Chain::Generators.new.initialize_mode([:branch, :short_circuit])
    scan.scan(Prism.parse(Input.read(root)).value)
    modules = JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
    p scan.survey(modules, gems) { |rows| shapes.concat(rows.map(&:first)) }
  end
  p shared: shapes.uniq.map(&:first).tally
end
