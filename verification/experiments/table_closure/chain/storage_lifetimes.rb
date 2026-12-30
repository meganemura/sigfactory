# frozen_string_literal: true

require_relative "covered_writers"

module Chain
  # Copying a field can only propagate an existing value. Solve those
  # inclusions by visiting each source once, retaining nil and all costs.
  class StorageLifetimes < CoveredWriters
    attr_reader :families

    def apply(model)
      @families = {}
      copy = super
      families.each do |id,fields|
        next unless Array===audit[id]
        fields.each do |source|
          next if source==id
          gate = "review:storage:#{source}"
          copy.prices[gate] = :review
          copy.graph.add(gate,:review,stop: :outside) unless copy.graph.rows.key?(gate)
          copy.graph.add(id,:gate,source:gate)
          model.graph.rows.fetch(source,[]).each do |edge|
            copy.graph.rows[id] << edge if edge.kind==:gate
          end
        end
      end
      copy
    end

    def collect(id)
      @queue = [id]
      seen = families[id] = Set.new
      terms = ["nil"]
      until @queue.empty?
        field_id = @queue.shift
        next unless seen.add?(field_id)
        events[field_id] ||= []
        terms.concat(super(field_id))
      end
      throw :stop,:unused unless @needs.include?(:lifetime_copy)
      terms.uniq
    end

    def resolve_store(node,key,host)
      return super unless Prism::InstanceVariableWriteNode===node ||
        Prism::InstanceVariableOrWriteNode===node || Prism::InstanceVariableAndWriteNode===node
      packet = packets.fetch(key)
      site = packet.sites.fetch([node.type,node.location.start_offset]).first
      leaves = copies(site.value,packet.body) || reader(site.value,key,host)
      return super unless leaves && !leaves.empty?
      owner = key.first.delete_prefix("::")
      return super unless owner==@current.delete_prefix("v:::").split("@",2).first
      @needs.merge(%i[lifetime_copy writer_packet host_writer])
      events[@current] << :lifetime_copy
      leaves.map do |leaf|
        if Prism::InstanceVariableReadNode===leaf
          @queue << field(key,leaf.name)
          "nil"
        elsif leaf==:nil
          "nil"
        else
          LITERALS.fetch(leaf.type)
        end
      end
    end

    # Only a plain reader on this object, resolved on the actual host.
    def reader(expr,key,host)
      return unless Prism::CallNode===expr && (!expr.receiver || Prism::SelfNode===expr.receiver) &&
        !expr.arguments && !expr.block && !expr.safe_navigation? && !expr.attribute_write? &&
        expr.name!=:method_missing && !Requirements::REFLECTION.include?(expr.name)
      target = [key.first,false,expr.name.to_s]
      return unless @index.defs.fetch(target,[]).size==1
      group = packets[target] ||= catch(:stop) { packet(target) }
      return unless Packet===group && !group.body.parameters
      body = group.body.body
      return unless Prism::StatementsNode===body && body.body.size==1 && Prism::InstanceVariableReadNode===body.body.first
      owner = key.first.delete_prefix("::")
      return unless lookup(host,false,target.last)==lookup(owner,false,target.last)
      events[@current] << :reader_copy
      [body.body.first]
    end

    def copies(expr,body)
      return [expr] if Prism::InstanceVariableReadNode===expr
      flow = @flows[body] ||= ExitSlice.analyze(body)
      leaves = flow&.values&.fetch(expr,nil)
      return unless leaves&.any? { |v| Prism::InstanceVariableReadNode===v }
      return unless leaves.all? { |v| v==:nil || Prism::InstanceVariableReadNode===v ||
        (Prism::Node===v && LITERALS.key?(v.type)) }
      leaves
    end
  end
end
