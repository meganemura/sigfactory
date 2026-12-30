# frozen_string_literal: true

require_relative "split_exits"

module Chain
  class HostWriters < WriterPackets
    include PricedProvider

    def provider_evidence = :host_writer

    def assignment(node,key,host)
      owner = key.first.delete_prefix("::")
      body = @index.defs.fetch(key).first
      path = "/runbox/app/#{@index.paths.fetch(body)}"
      expected = [owner,false,[path,body.location.start_line,key.last]]
      events[@current] << :host_check
      # A hidden body may still run via super or an alias. Never omit it.
      throw :stop,:hidden_writer unless lookup(host,false,key.last)==expected
      @needs << :host_writer
      snapshot = [@needs.dup,@sources.dup,@used.dup]
      result = catch(:stop) { super }
      return result if Array===result
      throw :stop,result unless Prism::InstanceVariableWriteNode===node || Prism::InstanceVariableOrWriteNode===node
      packet = packets[key]
      throw :stop,result unless Packet===packet
      sites = packet.sites.fetch([node.type,node.location.start_offset],[])
      throw :stop,result unless sites.one? && sites.first.name==node.name
      @needs,@sources,@used = snapshot
      rhs = sites.first.value
      throw :stop,result unless Prism::CallNode===rhs
      events[@current] << :provider_attempt
      residual(rhs,[key,host,false,0,packet.body])
    end
  end
end
