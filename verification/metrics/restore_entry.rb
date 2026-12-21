# frozen_string_literal: true

require_relative "../lean/selector_replay"

# Only round-trip values constructed by this process.
module RestoreEntry
  class Plain
    attr_accessor :field

    def initialize(value)
      @field = value
    end
  end

  class Hook < Plain
    def marshal_dump = field
    def marshal_load(value) = initialize(value)
  end

  def self.check
    lines = ["import RestoreEntry", "open Sigfactory.RestoreEntry"]
    {plain: Plain, hook: Hook, callback: Plain, later: Plain}.each do |kind, klass|
      original = klass.new(1)
      original.field = "restored"
      bytes = Marshal.dump(original)
      entries = []
      trace = TracePoint.new(:call) do |t|
        next unless t.defined_class == Plain && t.method_id == :initialize
        entries << t.binding.local_variable_get(:value)
      end
      callback = lambda do |obj|
        Plain.new(obj.field) if kind == :callback && Plain === obj
        obj
      end
      restored = trace.enable { Marshal.load(bytes, kind == :callback ? callback : nil) }
      direct = entries.dup
      trace.enable { Plain.new(restored.field) } if kind == :later
      raise unless restored.field == "restored"
      raise unless direct == (%i[hook callback].include?(kind) ? ["restored"] : [])
      raise unless entries == (kind == :plain ? [] : ["restored"])
      # Value tags 0 and 1 denote Integer and String respectively.
      tags = {Integer => 0, String => 1}
      events = entries.map { ".entry #{tags.fetch(_1.class)}" }
      events << ".restore #{tags.fetch(restored.field.class)}"
      term = "([#{events.join(",")}] : List Event)"
      lines << "#guard args #{term} == #{kind == :plain ? '[]' : '[1]'}"
      lines << "#guard fields #{term} == [1]"
      puts "#{kind} load entries=#{direct.size}, total=#{entries.size}"
    end
    SelectorReplay.verify(lines)
  end
end

RestoreEntry.check if $PROGRAM_NAME == __FILE__
