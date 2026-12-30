# frozen_string_literal: true

require_relative "active_bodies"
require_relative "implicit_results"

module Chain
  module MacroSources
    def load_facts(table,root)
      models = JSON.parse(File.read(File.join(root,".sigfactory/facts.json"))).fetch("models")
      @models = models.group_by { |m| m.fetch("name").delete_prefix("::") }
      @associations = ReflectedReaders.new(table,@late,models,@pins)
      @facts = {}
      self
    end

    def apply(model)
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

    def pinned_line(entry,suffix)
      info = entry&.last
      return unless Array===info && info.first.to_s.end_with?(suffix) && Integer===info[1] && info[1]>0
      pair = @pins.pinned_source(info.first)
      File.readlines(pair.last)[info[1]-1]&.strip if Array===pair
    end

    def query_source(host,node,entry)
      name = node.name.to_s
      events[@current] << :query
      line = pinned_line(entry,"/active_record/querying.rb")
      return unless line&.match?(/\Adelegate\(?\*QUERYING_METHODS, to: :all\)?\z/)
      file = @pins.pinned_source(entry.last.first).last
      defs = ResponseRoute.nodes(Prism.parse_file(file).value).grep(Prism::ConstantWriteNode).select { |n| n.name==:QUERYING_METHODS }
      return unless defs.one?
      list = defs.first.value
      list = list.receiver if Prism::CallNode===list && list.name==:freeze
      return unless Prism::ArrayNode===list && list.elements.all? { |n| Prism::SymbolNode===n } &&
        list.elements.any? { |n| n.unescaped==name }
      return unless @modules.dig(host,"objects")&.include?("ActiveRecord::Base")
      all = lookup(host,true,"all")
      return unless all&.first=="ActiveRecord::Scoping::Named::ClassMethods" &&
        pinned_line(all,"/active_record/scoping/named.rb")&.match?(/\Adef all\b/)
      rel = "#{host}::ActiveRecord_Relation"
      return unless @modules.dig(rel,"objects")&.include?("ActiveRecord::Relation")
      target = lookup(rel,false,name)
      events[@current] << :relation
      return unless target&.first=="ActiveRecord::FinderMethods" && target.last.is_a?(Array) && target.last[2]==name &&
        pinned_line(target,"/active_record/relation/finder_methods.rb")&.match?(/\Adef #{Regexp.escape(name)}(?:\(|\s|$)/)
      args = node.arguments&.arguments || []
      case node.name
      when :first,:last,:take,:first!,:last!,:take!
        return unless args.empty?
      when :find_by,:find_by!
        return unless args.one? && Prism::KeywordHashNode===args.first && args.first.elements.all? { |e| Prism::AssocNode===e }
      else return
      end
      return unless Graph.exact?("::#{host}")
      @needs << :relation_finder
      ["::#{host}","nil"]
    end

    def read_source(host,name,entry)
      owner,side,info = entry
      return if side
      if owner=="#{host}::GeneratedAssociationMethods"
        events[@current] << :association
        values = @associations.result("external:"+JSON.generate([["::#{owner}",false,name],nil]))
        return unless values&.include?("nil") && values.all? { |v| Graph.exact?(v) }
      elsif owner=="#{host}::GeneratedAttributeMethods"
        events[@current] << :attribute
        rows = @models.fetch(host,[])
        return unless rows.one?
        attrs = rows.first.fetch("attributes",[]).select { |a| a["name"]==name }
        return unless attrs.one? && Graph.exact?(attrs.first["reads"])
        return unless pinned_line(entry,"/active_model/attribute_methods.rb")&.start_with?("ActiveSupport::CodeGenerator.batch(generated_attribute_methods,")
        values = [attrs.first["reads"],"nil"].uniq
      elsif owner==host && info.first.start_with?("/runbox/app/app/") && @hosts[host]==[host]
        file = File.join(@root,info.first.delete_prefix("/runbox/app/"))
        return unless @files.key?(file)
        macros = ResponseRoute.nodes(Prism.parse_file(file).value).grep(Prism::CallNode).select { |n| n.location.start_line==info[1] }
        return unless macros.one?
        call = macros.first
        return unless !call.receiver && !call.block && %i[attr_reader attr_accessor].include?(call.name)
        events[@current] << :reader
        return unless lookup(host,true,call.name.to_s)==["Module",false,0]
        args = call.arguments&.arguments
        return unless args && args.all? { |a| Prism::SymbolNode===a } && args.one? { |a| a.unescaped==name }
        @needs.merge(%i[field_identity all_stores])
        return product("v:::#{host}@#{name}")+["nil"]
      else
        return
      end
      source = "reader:"+JSON.generate([host,owner,name])
      @sources << source
      @facts[source] = values.join(" | ")
      @needs << :product
      values
    end

    def invoke(host,eigen,node,depth)
      name = node.name.to_s
      entry = lookup(host,eigen,name)
      info = entry&.last
      return super unless Array===info && info[2]==name && String===info.first && !node.block && !node.attribute_write? &&
        !node.safe_navigation? && !Requirements::REFLECTION.include?(node.name) && node.name!=:method_missing
      values = if eigen && entry.first=="ActiveRecord::Querying"
                 query_source(host,node,entry)
               elsif eigen && entry.take(2)==[host,true] && @modules.dig(host,"objects")&.include?("ActiveSupport::CurrentAttributes") &&
                   pinned_line(entry,"/active_support/current_attributes.rb")&.include?("generate(singleton_class")
                 events[@current] << :current
                 instance = lookup(host,true,"instance")
                 if instance&.first=="ActiveSupport::CurrentAttributes" &&
                     pinned_line(instance,"/active_support/current_attributes.rb")&.start_with?("def instance") &&
                     lookup(host,false,name)
                   @needs << :current_instance
                   super(host,false,node,depth)
                 end
               elsif !eigen && !node.arguments
                 read_source(host,name,entry)
               end
      if !values && ["#{host}::GeneratedAssociationMethods","#{host}::GeneratedAttributeMethods"].include?(entry.first)
        throw :stop,:unverified_reader
      end
      return super unless values
      events[@current] << :source
      @needs.merge(%i[macro_source fixed_definitions active_location])
      values
    end

    class Returns < ActiveBodies::Returns
      include MacroSources
      def proof(id)
        result = super
        throw :stop,:unused unless @needs.include?(:macro_source)
        result
      end
    end

    class Fields < ActiveBodies::Fields
      include MacroSources
      def collect(id)
        result = super
        throw :stop,:unused unless @needs.include?(:macro_source)
        result
      end
    end
  end
end
