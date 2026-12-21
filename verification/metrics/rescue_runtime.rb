# frozen_string_literal: true

require "digest"
require "prism"

# Require before boot. Capture in a quiescent process after eager loading.
# Only top-level class syntax with unqualified, direct root bindings.
module RescueRuntime
  MATCH = Module.instance_method(:===)
  module_function

  def source(file, owner, selector)
    text = File.binread(file)
    tree = Prism.parse(text)
    raise ArgumentError unless tree.success?
    classes = tree.value.statements.body.grep(Prism::ClassNode).select do |c|
      c.constant_path.is_a?(Prism::ConstantReadNode) && c.name.to_s == owner
    end
    raise ArgumentError unless classes.one?
    defs = classes.first.body.body.grep(Prism::DefNode).select { |d| !d.receiver && d.name == selector }
    raise ArgumentError unless defs.one?
    chains = []
    defs.first.breadth_first_search do |n|
      raise ArgumentError if n.is_a?(Prism::ClassNode) || n.is_a?(Prism::ModuleNode) ||
                             (!n.equal?(defs.first) && n.is_a?(Prism::DefNode))
      if n.is_a?(Prism::BeginNode) && n.rescue_clause&.subsequent
        r = n.rescue_clause
        names = []
        while r
          raise ArgumentError unless r.exceptions.one? && r.exceptions.first.is_a?(Prism::ConstantReadNode)
          names << r.exceptions.first.name.to_s
          r = r.subsequent
        end
        chains << names
      end
      false
    end
    raise ArgumentError unless chains.one?
    [Digest::SHA256.hexdigest(text), defs.first.location.start_line, chains.first]
  end

  def capture(file, owner, selector)
    digest, line, names = source(file, owner.name, selector)
    impl = owner.instance_method(selector)
    path, start = impl.source_location
    return { status: :unconfirmed, reason: :source } unless impl.owner.equal?(owner) &&
      path && File.identical?(file, path) && start == line

    chain = [owner] + owner.ancestors.take_while { |m| !m.equal?(Object) }
    return { status: :unconfirmed, reason: :root } unless owner.ancestors.include?(Object)

    rows = names.map do |name|
      scopes = chain.uniq(&:object_id) + [Object]
      index = scopes.index { |m| m.const_defined?(name, false) }
      next { name: name, status: :missing } unless index
      scope = scopes.fetch(index)
      next { name: name, status: :autoload } if scope.autoload?(name, false)
      next { name: name, status: :shadow } unless scope.equal?(Object)
      klass = scope.const_get(name, false)
      next { name: name, status: :nonclass } unless klass.instance_of?(Class)
      matcher = Kernel.instance_method(:method).bind_call(klass, :===)
      standard = matcher == MATCH.bind(klass) && MATCH.owner.equal?(Module) && MATCH.source_location.nil?
      { name: name, status: :observed, depth: index, identity: klass.object_id,
        parent: klass.superclass&.name, direct: klass.superclass.equal?(StandardError), standard: standard }
    end
    pairs = rows.each_cons(2).map do |a, b|
      if [a, b].any? { |r| r[:status] != :observed }
        :unconfirmed
      elsif a[:identity] == b[:identity] || ![a, b].all? { |r| r[:direct] && r[:standard] }
        :rejected
      else
        :candidate
      end
    end
    { schema: 1, source: digest, ruby: RUBY_DESCRIPTION, owner: owner.name, selector: selector,
      status: :collected, rows: rows, pairs: pairs }
  rescue StandardError => e
    { status: :unconfirmed, reason: e.class.name }
  end
end
