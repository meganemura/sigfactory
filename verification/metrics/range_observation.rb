# frozen_string_literal: true

require "rbs"

# Run after boot, with a trusted zero-argument method and its generated RBS.
# Observe before comparing to avoid recording the probe's own iteration.
module RangeObservation
  def self.check(receiver, method, file, hours)
    callable = receiver.public_method(method)
    owner = callable.owner
    raise "anonymous owner" unless owner.name
    decls = RBS::Parser.parse_signature(File.read(file)).last
    matches = decls.select { |d| d.respond_to?(:name) && d.name.to_s == "::#{owner.name}" }
    raise "ambiguous owner" unless matches.one?
    members = matches.first.members.grep(RBS::AST::Members::MethodDefinition)
    methods = members.select { |m| m.kind == :instance && m.name == method }
    raise "ambiguous method" unless methods.one? && methods.first.overloads.one?
    result = methods.first.overloads.first.method_type.type.return_type
    raise "unexpected signature" unless result.to_s == "::Array[::Time]"

    trace = []
    observer = TracePoint.new(:call, :c_call) do |event|
      next unless %i[map each utc].include?(event.callee_id)

      trace << [event.event, event.callee_id, event.method_id, event.defined_class]
    end
    values = observer.enable(target_thread: Thread.current) { callable.call }
    expected = [[:c_call, :map, :map, Enumerable], [:c_call, :each, :each, Range]] +
               [[:c_call, :utc, :utc, Time.singleton_class]] * hours.size
    raise "dispatch changed" unless trace == expected
    raise "result changed" unless values.instance_of?(Array) && values.all? { |v| v.instance_of?(Time) && v.utc? } &&
                                  values.map(&:hour) == hours
    values.length
  end
end
