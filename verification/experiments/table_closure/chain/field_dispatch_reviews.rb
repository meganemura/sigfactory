# frozen_string_literal: true

require_relative "explicit_reviews"
require_relative "family_stores"

module Chain
  # Discharge dispatch only. The existing assumptions about other stores
  # and initialization survive even when every visible writer matches.
  class FieldDispatchReviews < ExplicitReviews
    def initialize(table,late)
      super
      @writers = FamilyStores::Index.new(table,late)
    end

    def index(root,pins)
      @writers.index(root)
      super
    end

    def review_target?(id) = id.start_with?("v:")

    def review_evidence
      proof = %i[fixed_definitions host_coverage field_dispatch_review]
      proof << :constant_identity if @explicit
      proof << :ordinary_new if @constructed
      proof
    end

    # Some charged providers are app concerns outside the slot inventory.
    # Verify the active owner and an unambiguous app definition, retaining
    # the universal external result charge.
    def verify_destination(host,eigen,name,edge)
      status = super
      return status unless status==:location && edge.source.start_with?("external:")
      owner,side,info = lookup(host,eigen,name)
      return status unless Array===info && info[2]==name && info.first.to_s.start_with?("/runbox/app/app/")
      key = ["::#{owner}",side,name]
      hits = @targets.fetch(method_id(key),[])
      return status unless hits.one? && hits.first.last==info.first && hits.first[1].location.start_line==info[1]
      :verified
    end

    def certify_branch(id,edges,index)

      @explicit = @constructed = false
      edge = edges[index]
      return :shape unless edge && edge.kind==:write && edge.source &&
        (%i[dispatch all_stores field_identity after_initialization lexical_self]-edge.requires).empty?
      return :mixed unless edges.all? { |e| %i[write gate].include?(e.kind) }
      owner,field = id.delete_prefix("v:::").split("@",2)
      return :field unless field
      name = "@#{field}"
      hosts = @hosts.fetch(owner,[]).to_set
      return :host if hosts.empty?
      return :dynamic if @writers.dynamic
      return :writer if @writers.writers.include?(name) || @writers.groups.keys.any? { |k| hosts.intersect?(@hosts[k].to_set) }
      matches = []
      @writers.writes[name].each do |site|
        key = @writers.owners[site]
        return :scope unless key
        klass = key.first.delete_prefix("::")
        family = @hosts.fetch(klass,[])
        return :unloaded if family.empty?
        common = family.to_set & hosts
        next if common.empty?
        return :inherited unless klass==owner
        return :complex unless Prism::InstanceVariableWriteNode===site || Prism::InstanceVariableOrWriteNode===site
        body = @writers.defs.fetch(key).first
        path = "/runbox/app/#{@writers.paths.fetch(body)}"
        hits = @targets.fetch(method_id(key),[])
        return :body unless hits.one? && hits.first.last==path
        d = hits.first[1]
        nodes = ResponseRoute.nodes(d)
        return :reflection if nodes.grep(Prism::CallNode).any? { |n| Requirements::REFLECTION.include?(n.name) }
        found = nodes.select { |n| n.type==site.type && n.location.start_offset==site.location.start_offset }
        return :identity unless found.one? && found.first.name==site.name
        call = found.first.value
        return :operand unless Prism::CallNode===call && !call.block && !call.attribute_write? &&
          !call.safe_navigation? && call.name!=:method_missing && !Requirements::REFLECTION.include?(call.name)
        return :hidden unless common.all? { |h| lookup(h,false,key.last)==[owner,false,[path,d.location.start_line,key.last]] }
        matches << [key,d,path,call]
      end
      return :multiplicity unless matches.size==edges.count { |e| e.kind==:write } &&
        edges.select { |e| e.kind==:write }.all? { |e| e.source==edge.source }
      matches.each do |key,d,path,call|
        if !call.receiver || Prism::SelfNode===call.receiver
          hosts.each do |host|
            status = verify_destination(host,false,call.name.to_s,edge)
            return status unless status==:verified
          end
        else
          @explicit = true
          status = verify_call(key,d,path,call,edge)
          return status unless status==:verified
        end
      end
      :verified
    end
  end
end
