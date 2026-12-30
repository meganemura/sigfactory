# frozen_string_literal: true

require_relative "product_baseline"

module Chain
  # Factorial contrasts. A marker can disappear at a predicate, or the
  # checker can withdraw a different premise. Neither certifies a type.
  module MarkerAudit
    def self.cause(reason)
      kind,label = Slots.read(reason)
      if kind == :name
        return :first_unknown if reason.include?("first unknown:")
        return :receiver if reason.include?("because the receiver")
        return :result if reason.include?("because the result of")
        return :field
      end
      if label.start_with?("other:")
        case reason.to_s
        when /Ruby itself may call/ then return :ruby_entry
        when /may call/ then return :possible_caller
        when /no call the checker/ then return :no_call
        when /the read of it/ then return :read
        when /the call at/ then return :call
        when /the value passed at/ then return :passed
        when /is a struct/ then return :struct
        end
        return :other
      end
      label
    end

    def self.labels(control,targets,excluded,arms)
      raise "unknown entry" unless excluded.subset?(targets)
      raise "unexpected arm" unless arms.keys.sort == %i[both l p]
      targets.to_h do |id|
        raise "baseline drift" unless control.fetch(id).first == :untyped
        kinds = arms.transform_values { |inventory| ProductBaseline.category(inventory[id]) }
        raise "lost slot" if kinds.value?(:absent)
        label = if excluded.include?(id)
          :entry
        elsif kinds[:both] != :product
          kinds[:both]
        elsif kinds[:l] == :product
          kinds[:p] == :product ? :either : :library
        else
          kinds[:p] == :product ? :parameter : :joint
        end
        [id,[label,kinds]]
      end
    end

    def self.audit(control_root,targets,paths)
      control = inventory(control_root)
      plan = JSON.parse(File.read(File.join(paths.fetch(:both),"input")))
      inputs = plan.values.reduce({},:merge)
      entries = inputs.keys.grep(/^p:/).to_set
      seen = {}
      arms = %i[both l p].to_h do |arm|
        wanted = inputs.select { |k,_| arm == :both || k.start_with?("#{arm}:") }
        if wanted.empty?
          [arm,control]
        else
          path = paths.fetch(arm)
          actual = JSON.parse(File.read(File.join(path,"input"))).values.reduce({},:merge)
          raise "plan drift" unless actual == wanted
          rounds = JSON.parse(File.read(File.join(path,"seen")))
          raise "writer did not run" if rounds.empty?
          reached = rounds.flatten.uniq
          raise "foreign marker" unless (reached - wanted.values).empty?
          seen[arm] = [wanted.size,reached.size,rounds.size,rounds.last.size]
          [arm,inventory(File.join(path,"app"))]
        end
      end
      both = File.join(paths.fetch(:both),"app")
      data = Slots.without_db(JSON.parse(File.read(File.join(both,".sigfactory/results.json"))),both)
      reasons = Slots.slots(data).to_h { |row| [Slots.id(row),row.reason] }
      rows = labels(control,targets,entries,arms).map do |id,(label,kinds)|
        type = arms[:both].fetch(id)[1]
        marks = type.to_s.scan(/::KeystoneTrace\d+/).uniq
        raise "foreign trace" unless (marks - inputs.values).empty?
        reason = cause(reasons.fetch(id)) if label == :untyped
        [id,label,kinds,marks,reason]
      end
      [rows,seen]
    end
  end
end
