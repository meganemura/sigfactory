# frozen_string_literal: true

require_relative "projected_exits"

module Chain
  # A module instance method can run with either an instance or a
  # class/module object as self. Keep the definition side separate
  # from the host side for each subsequent send.
  class DualHosts < ProjectedExits
    def required_evidence = :dual_hosts

    def index(root,pins)
      @extensions = Hash.new { |h,k| h[k]=[] }
      @modules.each do |host,info|
        info.fetch("itself",[]).each { |ancestor| @extensions[ancestor] << host }
      end
      super
    end

    def proof(id)
      match = id.match(/\Am:(::[\w:]+)([.#])(.+)\z/)
      throw :stop,:key unless match
      key = [match[1],match[2]==".",match[3]]
      owner = key.first.delete_prefix("::")
      throw :stop,:unloaded unless @modules.key?(owner)
      entry = lookup(owner,key[1],key.last)
      throw :stop,:owner unless entry && entry.take(2)==[owner,key[1]]
      info = entry.last
      throw :stop,:location unless Array===info && info.first.to_s.start_with?("/runbox/app/app/") && info[2]==key.last
      recover_app(key,info)
      hits = @targets.fetch(id,[])
      throw :stop,:definition unless hits.one?
      actual,body,path = hits.first
      throw :stop,:position unless actual==key && [path,body.location.start_line]==info.take(2)
      instances = key[1] ? [] : @hosts.fetch(owner,[])
      extensions = @extensions.fetch(key[1] ? "<#{owner}>" : owner,[])
      throw :stop,:singleton_chain if key[1] && !extensions.include?(owner)
      events[id] << :instances unless instances.empty?
      events[id] << :extensions unless extensions.empty?
      events[id] << :both if instances.any? && extensions.any?
      hosts = instances.product([false]) + extensions.product([true])
      throw :stop,:no_host if hosts.empty?
      # A shadowed implementation may still run through super. Do not
      # drop those hosts or use another body's return for them.
      throw :stop,:shadow unless hosts.all? { |host,side| lookup(host,side,key.last)==entry }
      @steps,@sources,@needs,@used = 0,Set.new,Set[:dual_hosts,:fixed_definitions,:host_coverage,:body_identity],Set.new
      events[id] << :verified_hosts
      types = hosts.uniq.flat_map do |host,side|
        terms = summarize(body,key,host,side,0)
        throw :stop,:empty if terms.empty? || terms.any? { |t| !complete?(t) }
        terms
      end
      types.uniq
    end

    def exit_terms(leaves,ctx)
      return super unless leaves.size==1 && !leaves.first.is_a?(Projection)
      events[@current] << :single_exit
      leaf_terms(leaves.first,ctx)
    end
  end
end
