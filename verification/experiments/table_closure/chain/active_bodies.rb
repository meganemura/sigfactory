# frozen_string_literal: true

require_relative "exception_results"
require_relative "writer_packets"

module Chain
  module ActiveBodies
    attr_accessor :cohort

    def index(root,pins)
      @coordinates,@recovered = {},{}.compare_by_identity
      @root = root
      super
    end

    # A source_location may identify the macro call rather than a def.
    # Refuse any same-line ambiguity, including dynamically built bodies.
    def locate(key,info)
      owner = key.first.delete_prefix("::")
      path,line,name = info
      return unless name==key.last && String===path
      app = path.start_with?("/runbox/app/app/")
      file = if app
               rel = path.delete_prefix("/runbox/app/")
               return unless rel.match?(%r{\Aapp/[\w./-]+\.rb\z}) && !rel.split("/").include?("..")
               File.join(@root,rel)
             elsif path.start_with?("/runbox/gems/")
               pin = @pins.pinned_source(path)
               pin.last if Array===pin
             end
      return unless file && File.file?(file)
      raw = @modules.dig(owner,key[1] ? "own" : "methods",name)
      return unless raw==info && !@late.include?([owner,name])
      nodes = @coordinates[file] ||= begin
        tree = Prism.parse_file(file)
        raise "invalid source" unless tree.success?
        ResponseRoute.nodes(tree.value).group_by { |n| n.location.start_line }
      end
      row = nodes.fetch(line,[])
      defs = row.grep(Prism::DefNode)
      unless defs.one? && defs.first.name.to_s==name
        events[@current] << (defs.empty? ? :macro_location : :ambiguous)
        return
      end
      body = defs.first
      return if body.receiver && !body.receiver.is_a?(Prism::SelfNode)
      return if row.grep(Prism::CallNode).any? { |c| %i[define_method define_singleton_method alias_method attr_reader attr_writer attr_accessor delegate].include?(c.name) }
      return if ResponseRoute.nodes(body).any? { |n| %i[super_node forwarding_super_node constant_read_node constant_path_node].include?(n.type) }
      @recovered[body] = app ? :app_location : :gem_location
      body
    end

    def invoke(host,eigen,node,depth)
      owner,side,info = lookup(host,eigen,node.name.to_s)
      if Array===info && info[2]==node.name.to_s && String===info.first
        key = ["::#{owner}",side,info[2]]
        if info.first.start_with?("/runbox/app/app/")
          recover_app(key,info)
        elsif info.first.start_with?("/runbox/gems/")
          pin = @pins.pinned_source(info.first)
          if Array===pin
            rows = bodies(pin.last)
            unless rows.any? { |k,d| k==key && d.location.start_line==info[1] }
              d = locate(key,info)
              rows << [key,d] if d
            end
          end
        end
      end
      super
    end

    def recover_app(key,info)
      id = method_id(key)
      return unless @targets.fetch(id,[]).empty?
      d = locate(key,info)
      @targets[id] = [[key,d,info.first]] if d
    end

    def summarize(body,*rest)
      if (kind = @recovered[body])
        events[@current] << kind
        @needs << :active_location
      end
      super
    end

    class Returns < ExceptionResults
      include ActiveBodies
      def eligible?(id)
        super
        cohort.include?(id)
      end
      def required_evidence = :active_location

      def proof(id)
        if @targets.fetch(id,[]).empty? && (m = id.match(/\Am:(::[\w:]+)([.#])(.+)\z/))
          key = [m[1],m[2]==".",m[3]]
          entry = lookup(m[1].delete_prefix("::"),key[1],key.last)
          recover_app(key,entry.last) if entry && Array===entry.last && entry.last.first.to_s.start_with?("/runbox/app/app/")
        end
        hits = @targets.fetch(id,[])
        return super unless hits.one?
        key,d,path = hits.first
        owner = key.first.delete_prefix("::")
        return super if key[1] || !@hosts[owner].empty?
        expected = [owner,false,[path,d.location.start_line,key.last]]
        extended = @modules.filter_map { |h,mod| h if mod.fetch("itself",[]).include?(owner) }
        throw :stop,:no_concrete_host if extended.empty?
        throw :stop,:extension unless extended.all? { |h| lookup(h,true,key.last)==expected }
        @steps,@sources,@needs,@used = 0,Set.new,Set[:active_location,:fixed_definitions,:host_coverage,:body_identity],Set.new
        events[id] << :extension
        types = extended.flat_map { |h| summarize(d,key,h,true,0) }.uniq
        throw :stop,:empty if types.empty? || types.any? { |t| !complete?(t) }
        types
      end
    end

    class Fields < WriterPackets
      include ActiveBodies
      def collect(id)
        throw :stop,:outside unless cohort.include?(id)
        result = super
        throw :stop,:unused unless @needs.include?(:active_location)
        result
      end
    end
  end
end
