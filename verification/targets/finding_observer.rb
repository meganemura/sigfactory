# frozen_string_literal: true

# Run with rails runner in a disposable CodeTriage test app.
require "json"
require "digest"

module MissingArgumentProbe
  module_function

  def snapshot(repo, arg, outer = nil, prepare: true)
    klass = repo.class
    klass.define_attribute_methods if prepare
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

  def observe(repo, path, method, line, facts, outer = nil, readers = [], arg = nil)
    events = []
    returns = []
    active = nil
    observer = TracePoint.new(:call, :c_call, :return, :raise) do |tp|
      if active
        raise "unexpected event in reader" unless tp.event == :return && tp.self.equal?(repo) &&
          tp.method_id.to_s == active.fetch("name") && tp.defined_class == repo.class
        returns << { name: active.fetch("name"), definition: active.fetch("definition"),
                     lookup: snapshot(repo, arg, outer, prepare: false) }
        active = nil
        next
      end
      next if tp.event == :return || tp.event == :raise
      if (expected = readers[returns.size]) && tp.self.equal?(repo) && tp.callee_id.to_s == expected.fetch("name")
        raise "reader dispatch mismatch" unless tp.event == :call && tp.defined_class == repo.class &&
          tp.method_id == tp.callee_id && tp.path == path && tp.lineno == expected.fetch("definition")
        active = expected
        next
      end
      if tp.self.equal?(repo) && tp.method_id == :method_missing
        raise "missing reader return" unless returns.size == readers.size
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
    result = { lookup: facts, events: events, outcome: outcome }
    result[:returns] = returns unless readers.empty?
    result
  end

end
