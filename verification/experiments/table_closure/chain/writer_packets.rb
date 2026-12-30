# frozen_string_literal: true

require_relative "family_stores"

module Chain
  # Definition identity is a method fact. Completeness of stores, the
  # RHS proof and the storage review remain field-specific.
  class WriterPackets < FamilyStores
    Packet = Data.define(:body,:sites,:tuples)
    attr_reader :writers_by_field,:packets

    def apply(model)
      @packets = {}
      @writers_by_field = Hash.new { |h,id| h[id] = Set.new }
      super
    end

    def packet(key)
      body = @index.defs.fetch(key).first
      owner = key.first.delete_prefix("::")
      path = "/runbox/app/#{@index.paths.fetch(body)}"
      expected = [path,body.location.start_line,key.last]
      throw :stop,:definition unless lookup(owner,false,key.last)==[owner,false,expected]
      entries = @targets.fetch(method_id(key),[])
      throw :stop,:identity unless entries.one? && entries.first.last==path
      d = entries.first[1]
      parts = ResponseRoute.nodes(d)
      throw :stop,:reflection if parts.grep(Prism::CallNode).any? { |c| Requirements::REFLECTION.include?(c.name) }
      sites = parts.group_by { |n| [n.type,n.location.start_offset] }
      tuples = {}.compare_by_identity
      parts.grep(Prism::MultiWriteNode).each do |multi|
        next if multi.rest || !multi.rights.empty?
        next unless Prism::ArrayNode===multi.value && multi.value.elements.none? { |e| Prism::SplatNode===e }
        next unless multi.lefts.all? { |t| Prism::InstanceVariableTargetNode===t || Prism::LocalVariableTargetNode===t }
        multi.lefts.each_with_index { |target,i| tuples[target] = multi.value.elements[i] }
      end
      Packet.new(d,sites,tuples)
    end

    def assignment(node,key,host)
      writers_by_field[@current] << [host,key]
      events[@current] << :reuse if packets.key?(key)
      group = packets[key] ||= catch(:stop) { packet(key) }
      throw :stop,group unless Packet===group
      matches = group.sites.fetch([node.type,node.location.start_offset],[])
      throw :stop,:identity unless matches.one? && matches.first.name==node.name
      site = matches.first
      d = group.body
      @needs << :writer_packet
      if Prism::InstanceVariableTargetNode===site
        throw :stop,:complex unless group.tuples.key?(site)
        events[@current] << :tuple
        rhs = group.tuples.fetch(site)
      else
        throw :stop,:complex unless Prism::InstanceVariableWriteNode===site || Prism::InstanceVariableOrWriteNode===site
        if key.last!="initialize" && Prism::StatementsNode===d.body && d.body.body.last.equal?(site) && terminal_source?(key)
          @needs << :terminal_assignment
          return product(method_id(key))
        end
        rhs = site.value
      end
      values = value(rhs,[key,host,false,0,d])
      throw :stop,:empty if values.empty? || values.any? { |v| !complete?(v) }
      values
    end
  end
end
