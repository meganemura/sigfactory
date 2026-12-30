# frozen_string_literal: true

require_relative "host_writers"

module Chain
  class CoveredWriters < HostWriters
    attr_reader :coverage, :values_by_field

    def apply(model)
      @coverage,@values_by_field = {},{}
      super
    end

    # Inventory every overlapping host before trying to type any RHS.
    # Inherited storage review still covers writes outside this index.
    def collect(id)
      @inventory_sites = []
      @indexing = true
      state = catch(:stop) { super }
      @coverage[id] = Array===state ? :indexed : state
      events[id].map! { |e| e==:bounded ? :indexed_site : e }
      @indexing = false
      @steps = 0
      results = @inventory_sites.map do |node,key,host|
        catch(:stop) { resolve_store(node,key,host) }
      end
      @values_by_field[id] = results.map { |r| Array===r ? :bounded : r }
      throw :stop,state unless Array===state
      results.each { |r| throw :stop,r unless Array===r }
      @needs << :covered_writers
      (results.flatten(1)+["nil"]).uniq
    end

    def assignment(node,key,host)
      return super unless @indexing
      owner = key.first.delete_prefix("::")
      body = @index.defs.fetch(key).first
      path = "/runbox/app/#{@index.paths.fetch(body)}"
      expected = [owner,false,[path,body.location.start_line,key.last]]
      throw :stop,:hidden_writer unless lookup(host,false,key.last)==expected
      group = packets[key] ||= catch(:stop) { packet(key) }
      throw :stop,group unless Packet===group
      sites = group.sites.fetch([node.type,node.location.start_offset],[])
      throw :stop,:identity unless sites.one? && sites.first.name==node.name
      @inventory_sites << [node,key,host]

      # The parent uses a nonempty array to distinguish an absent site.
      [:indexed]
    end

    def resolve_store(node,key,host)
      snapshot = [@needs.dup,@sources.dup,@used.dup]
      result = catch(:stop) { assignment(node,key,host) }
      return result if Array===result
      packet = packets[key]
      throw :stop,result unless Packet===packet && key.last!="initialize" && terminal_source?(key)
      throw :stop,result if result==:hidden_writer
      matches = packet.sites.fetch([node.type,node.location.start_offset],[])
      throw :stop,result unless matches.one? && matches.first.name==node.name
      throw :stop,result unless Prism::InstanceVariableWriteNode===node || Prism::InstanceVariableOrWriteNode===node
      throw :stop,result unless exits_with?(packet.body.body,matches.first)
      @needs,@sources,@used = snapshot
      @needs.merge(%i[writer_packet host_writer terminal_assignment])
      events[@current] << :branch_store
      product(method_id(key))
    end

    # Only paths that preserve the assigned object through method exit.
    # Never cross ensure, rescue, loops, a call, or a tuple return.
    def exits_with?(expr,site)
      return false unless expr
      return true if expr.equal?(site)
      case expr
      when Prism::StatementsNode
        expr.body.any? { |n| Prism::ReturnNode===n && exits_with?(n,site) } ||
          exits_with?(expr.body.last,site)
      when Prism::ReturnNode
        args = expr.arguments&.arguments
        args && args.one? && exits_with?(args.first,site)
      when Prism::ParenthesesNode then exits_with?(expr.body,site)
      when Prism::IfNode then exits_with?(expr.statements,site) || exits_with?(expr.subsequent,site)
      when Prism::UnlessNode then exits_with?(expr.statements,site) || exits_with?(expr.else_clause,site)
      when Prism::ElseNode then exits_with?(expr.statements,site)
      when Prism::CaseNode
        expr.conditions.any? { |arm| exits_with?(arm.statements,site) } || exits_with?(expr.else_clause,site)
      when Prism::AndNode,Prism::OrNode then exits_with?(expr.right,site)
      when Prism::LocalVariableWriteNode then exits_with?(expr.value,site)
      else false
      end
    end
  end
end
