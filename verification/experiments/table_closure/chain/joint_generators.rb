# frozen_string_literal: true

require_relative "joint_sources"
require_relative "pinned_dispatch"

module Chain
  class JointGenerators < PinnedDispatch
    MARKERS = {attributes: /CodeGenerator\.batch\(generated_attribute_methods,/,
      associations: /CodeGenerator\.batch\(model\.generated_association_methods,|^def #\{name\}$/,
      scopes: /^proc do\b/, current: /Delegation\.generate\(singleton_class/}.freeze

    def initialize(root,project)
      super
      @models = JSON.parse(File.read(File.join(project,".sigfactory/facts.json"))).fetch("models")
      @declarations = Set.new
      Dir.glob(File.join(root,"app/models/**/*.rb")).each do |file|
        tree = Prism.parse_file(file)
        declarations(tree.value,nil) if tree.success?
      end
    end

    def declarations(node,owner)
      if Prism::ClassNode === node || Prism::ModuleNode === node
        path = node.constant_path.slice
        owner = path.start_with?("::") ? path : "#{owner}::#{path}"
      elsif Prism::CallNode === node && !node.receiver && %i[scope attribute].include?(node.name)
        arg = node.arguments&.arguments&.first
        @declarations << [owner,node.name,arg.unescaped] if Prism::SymbolNode === arg
      end
      node.compact_child_nodes.each { |child| declarations(child,owner) }
    end

    def check(token,kind)
      name,singleton,method = JSON.parse(token.delete_prefix("external:")).first
      path,line = @modules.dig(name.delete_prefix("::"),singleton ? "own" : "methods",method)
      return :source unless path.start_with?("/runbox/gems/") && PinnedDispatch.pinned?(path,@lock)
      file = File.realpath(File.join(@root,path.delete_prefix("/runbox/gems/")))
      return :source unless file.start_with?(@root + "/") && line.is_a?(Integer) && line.positive?
      text = File.readlines(file)[line-1]&.strip
      return :marker unless MARKERS.fetch(kind).match?(text)
      if %i[attributes associations].include?(kind)
        owner = name.sub(/::Generated(Association|Attribute)Methods$/,"")
        model = @models.find { |m| m["name"].delete_prefix("::") == owner.delete_prefix("::") }
        return :metadata if !singleton && owner != name && model&.fetch(kind.to_s,[])&.any? { |a| a["name"] == method }
      elsif @declarations.include?([name,kind == :scopes ? :scope : :attribute,method])
        return :syntax
      end
      :missing
    rescue SystemCallError
      :source
    end

    def self.report(data,runs,pairs)
      origins = OriginLimits.groups(data,pairs.map(&:last))
      PaidLimits.measure(data,nil) do |keys|
        result = data.flat_map.with_index do |row,i|
          scan = new(*pairs[i])
          paid = keys.filter_map { |app,key| key if app == i }.to_set
          JointSources.rows(row,runs[i],paid).filter_map do |sources,paths|
            next unless paths.all? { |_,step| step == 0 } && paths.map(&:first).to_set == sources
            next unless sources.all? { |key| MARKERS.key?(origins[i][key]) }
            sources.map { |key| kind = origins[i][key]; [kind,scan.check(key,kind)] }.uniq
          end
        end
        p result.tally
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::JointGenerators.report(data,runs,pairs)
end
