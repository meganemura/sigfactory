# frozen_string_literal: true

# Run with rails runner in a disposable CodeTriage test app.
require "json"
require "digest"

module MissingArgumentProbe
  module_function

  def snapshot(repo, arg)
    klass = repo.class
    klass.define_attribute_methods
    defined_method = repo.singleton_class.ancestors.any? do |owner|
      [owner.public_instance_methods(false), owner.protected_instance_methods(false),
       owner.private_instance_methods(false)].any? { _1.include?(arg.to_sym) }
    end
    facts = {
      defined: defined_method, generated: klass.attribute_names.include?(arg),
      matched: !!repo.send(:matched_attribute_method, arg), responds: repo.respond_to?(arg.to_sym, true)
    }
    handler = repo.method(:method_missing)
    facts[:handlers] = []
    while handler
      facts[:handlers] << handler.owner.to_s
      handler = handler.super_method
    end
    facts[:file] = klass.const_get(:File).equal?(File)
    facts
  end

  def observe(repo, path, method, line, facts)
    events = []
    observer = TracePoint.new(:call, :c_call) do |tp|
      if tp.self.equal?(repo) && tp.method_id == :method_missing
        events << [tp.event, tp.defined_class.to_s]
      elsif tp.method_id == :join && File.expand_path(tp.path) == path && tp.lineno == line
        events << [tp.event, "join"]
      end
    end
    begin
      result = observer.enable { repo.public_send(method) }
      outcome = { returned: result }
    rescue NameError => e
      frame = e.backtrace_locations.find { |loc| loc.absolute_path == path }
      outcome = { exception: e.class.name, name: e.name, receiver: e.receiver.equal?(repo), line: frame&.lineno }
    end
    { lookup: facts, events: events, outcome: outcome }
  end

end
