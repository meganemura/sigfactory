# frozen_string_literal: true

# Run with rails runner in a disposable CodeTriage test app.
require "json"
require "digest"

module MissingArgumentProbe
  module_function

  def snapshot(repo, arg, outer = nil)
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
    if outer
      receiver = outer.split(".").first
      facts[:ready] = receiver == "self" ||
        (klass.const_defined?(receiver) && !klass.autoload?(receiver) && !!klass.const_get(receiver))
    else
      facts[:file] = klass.const_get(:File).equal?(File)
    end

    facts
  end

  # Stop at the argument, before any later arguments or the outer operation.
  def intercept(repo, method, arg, outer)
    token = Object.new
    repo.define_singleton_method(arg) { throw token, token }
    facts = snapshot(repo, arg, outer)
    hit = catch(token) { repo.public_send(method); nil }
    raise "argument not reached" unless hit.equal?(token)
    { lookup: facts, intercepted: arg }
  end

  def observe(repo, path, method, line, facts, outer = nil)
    events = []
    observer = TracePoint.new(:call, :c_call) do |tp|
      if tp.self.equal?(repo) && tp.method_id == :method_missing
        events << [tp.event, tp.defined_class.to_s]
      elsif outer && tp.callee_id.to_s == outer.split(".").last
        raise "unexpected outer call"
      elsif !outer && tp.method_id == :join && File.expand_path(tp.path) == path && tp.lineno == line
        events << [tp.event, "join"]
      end
    end
    begin
      result = observer.enable { repo.public_send(method) }
      raise "expected argument failure" if outer
      outcome = { returned: result }
    rescue NameError => e
      frame = e.backtrace_locations.find { |loc| loc.absolute_path == path }
      outcome = { exception: e.class.name, name: e.name, receiver: e.receiver.equal?(repo), line: frame&.lineno }
    end
    { lookup: facts, events: events, outcome: outcome }
  end

end
