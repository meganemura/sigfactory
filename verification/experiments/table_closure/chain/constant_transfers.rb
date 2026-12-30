# frozen_string_literal: true

require_relative "argument_results"
require_relative "active_bodies"
require_relative "ordered_slice"

module Chain
  # Keep the singleton distinct from an instance through frame changes.
  class ConstantTransfers < ArgumentResults
    include ActiveBodies
    include OrderedSlice::Reads

    def eligible?(id)
      super
      cohort.include?(id)
    end

    def required_evidence = :constant_transfer

    def singleton_name(term)
      return unless String===term
      term[/\Asingleton\(::([A-Z]\w*(?:::[A-Z]\w*)*)\)\z/,1]
    end

    def complete?(term)
      name = singleton_name(term)
      return super unless name
      @constants.include?(name) && @modules.key?(name) && !@pending.include?(name) &&
        name.split("::").none? { |n| @unstable.include?(n) } && !%w[Object BasicObject].include?(name)
    end

    def value(node,ctx)
      return super unless Prism::ConstantReadNode===node || Prism::ConstantPathNode===node
      events[@current] << :constant_value
      type = seed(node,ctx.first)
      throw :stop,:constant unless type && complete?(type)
      @needs.merge(%i[constant_identity constant_transfer fixed_definitions])
      events[@current] << :resolved_constant
      [type]
    end

    def product(id)
      type = @model.seeds[id]
      if singleton_name(type) && complete?(type)
        @sources << id
        @needs.merge(%i[constant_transfer fixed_definitions])
        events[@current] << :product_class
        return [type]
      end
      super
    end

    def opaque_source?(id)
      return true if id!=@current && singleton_name(@model.seeds[id])

      return false if @reading_receiver && id.start_with?("m:")
      super
    end

    def send_result(node,ctx)
      recv = node.receiver
      return super if !recv || Prism::SelfNode===recv ||
        node.attribute_write?
      old_caller,old_reading = @caller,@reading_receiver
      begin
        @reading_receiver = true
        types = value(recv,ctx).uniq
        throw :stop,:empty_receiver if types.empty?
        @caller,@reading_receiver = ctx,old_reading
        check_block(node.block) if node.block
        types.flat_map do |type|
          if (name = singleton_name(type))
            throw :stop,:identity unless complete?(type)
            events[@current] << :class_dispatch
            invoke(name,true,node,ctx[3])
          else
            throw :stop,:opaque_receiver unless String===type && Graph.exact?(type)
            next ["nil"] if type=="nil" && node.safe_navigation?
            klass = {"true"=>"TrueClass","false"=>"FalseClass","nil"=>"NilClass"}.fetch(type,type.delete_prefix("::"))
            hosts = type=="bool" ? %w[TrueClass FalseClass] : @hosts.fetch(klass,[])
            throw :stop,:host if hosts.empty?
            @needs << :host_coverage
            hosts.flat_map { |h| invoke(h,false,node,ctx[3]) }
          end
        end
      ensure
        @caller,@reading_receiver = old_caller,old_reading
      end
    end
  end
end
