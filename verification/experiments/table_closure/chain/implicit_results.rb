# frozen_string_literal: true

require_relative "chain_results"
require_relative "reflected_readers"

module Chain
  class ImplicitResults < ChainResults
    def initialize(table,late)
      super
      @table = table
    end

    def load_readers(product)
      models = JSON.parse(File.read(File.join(product,".sigfactory/facts.json"))).fetch("models")
      @models = models.group_by { |m| m.fetch("name").delete_prefix("::") }
      @associations = ReflectedReaders.new(@table,@late,models,@pins)
      self
    end

    def eligible?(id)
      super
      @targets.fetch(id,[]).any? do |_,body,_|
        ResponseRoute.nodes(body).any? { |n| Prism::CallNode===n && !n.receiver && !n.arguments }
      end
    end

    def required_evidence = :implicit_reader

    def apply(model)
      @facts = {}
      copy = super
      copy.instance_variable_set(:@seeds,model.seeds.merge(@facts.slice(*copy.graph.rows.keys)))
      copy
    end

    def link(graph,id,term)
      @sources.each do |source|
        next unless @facts.key?(source) && !graph.rows.key?(source)
        graph.add(source,:product,literal:@facts.fetch(source),requires:[:product])
      end
      super
    end

    def attribute(host,name,info)
      rows = @models.fetch(host,[])
      return unless rows.one?
      matches = rows.first.fetch("attributes",[]).select { |a| a["name"]==name }
      return unless matches.one? && Graph.exact?(matches.first["reads"])
      return unless info[2]==name && info[0].end_with?("/active_model/attribute_methods.rb")
      pin = @pins.pinned_source(info.first)
      return unless Array===pin && Integer===info[1] && info[1].positive?
      line = File.readlines(pin.last)[info[1]-1]
      return unless line&.strip&.start_with?("ActiveSupport::CodeGenerator.batch(generated_attribute_methods,")
      [matches.first.fetch("reads"),"nil"].uniq
    end

    def plain_reader(host,name,info)
      path,line,original = info
      return unless original==name && path.start_with?("/runbox/app/app/") && @hosts[host]==[host]
      file = File.join(@root,path.delete_prefix("/runbox/app/"))
      macros = @macros.fetch(file,[]).select { |n| n.location.start_line==line }
      return unless macros.one?
      call = macros.first
      return unless !call.receiver && !call.block && %i[attr_reader attr_accessor].include?(call.name)
      return unless lookup(host,true,call.name.to_s)==["Module",false,0]
      args = call.arguments&.arguments
      return unless args && args.all? { |a| Prism::SymbolNode===a } && args.one? { |a| a.unescaped==name }
      id = "v:::#{host}@#{name}"
      return unless @model.seeds.key?(id) || opaque_source?(id)
      @needs.merge(%i[field_identity all_stores])
      product(id)+["nil"]
    end

    def index(root,pins)
      @root = root
      @macros = {}
      super
      @files.each_key do |file|
        @macros[file] = ResponseRoute.nodes(Prism.parse_file(file).value).grep(Prism::CallNode)
      end
      self
    end

    def invoke(host,eigen,node,depth)
      return super if eigen || node.receiver || node.arguments || node.block
      name = node.name.to_s
      owner,side,info = lookup(host,false,name)
      events[@current] << :implicit
      return super unless !side && Array===info && String===info.first
      types = case owner
              when "#{host}::GeneratedAssociationMethods"
                events[@current] << :association
                token = "external:"+JSON.generate([["::#{owner}",false,name],nil])
                values = @associations.result(token)
                values if values&.include?("nil") && values.all? { |t| Graph.exact?(t) }
              when "#{host}::GeneratedAttributeMethods"
                events[@current] << :attribute
                attribute(host,name,info)
              when host
                plain_reader(host,name,info)
              end
      throw :stop,:unverified_reader if !types && ["#{host}::GeneratedAttributeMethods","#{host}::GeneratedAssociationMethods"].include?(owner)
      return super unless types
      if host!=owner
        source = "reader:"+JSON.generate([host,owner,name])
        @sources << source
        @facts[source] = types.join(" | ")
        @needs << :product
      end
      events[@current] << :reader
      @needs.merge(%i[implicit_reader fixed_definitions])
      types
    end
  end
end
