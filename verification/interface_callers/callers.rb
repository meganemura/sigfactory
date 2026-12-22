# SIGFACTORY=<checkout> bundle exec ruby callers.rb APP, after run.rb: for each finding that an interface added,
# whether the caller surely passes a wrong value (STAYS) or may pass a right one (AWAY).
require "json"; require "open3"; require "prism"; require "set"
$LOAD_PATH.unshift "#{ENV.fetch("SIGFACTORY")}/lib"; %w[sigfactory sigfactory/project sigfactory/signatures sigfactory/reassigned sigfactory/next_values sigfactory/results].each { require _1 }
app = File.expand_path(ARGV[0]); Dir.chdir(app); S = Sigfactory
needs = File.read("sig/interface_parameters.rbs").scan(/^interface (\S+)\n(.*?)^end/m).to_h { |n, b| [n, b.scan(/def `?([^`\s]+?)`?: \(\?\)/).flatten] }
added = (File.readlines("after.txt") - File.readlines("before.txt")).filter_map { |l| [$1, $2.to_i, $3, $4] if l =~ /\A(\S+\.rb):(\d+):\d+: \[error\] Cannot pass a value of type `(.*)` as an argument of type `.*?::(_Needs_\w+)/ }
texts = Dir.glob("{app,lib,test,config}/**/*.rb").to_h { [_1, File.read(_1)] }
# A name that some object may answer though its class does not: a def that is no plain instance method of a class.
loose = Set.new
texts.each_value do |t|
  q = [[Prism.parse(t).value, nil]]
  while (n, home = q.pop)
    if n.is_a?(Prism::DefNode) then loose << n.name.to_s if (n.receiver && !n.receiver.is_a?(Prism::SelfNode)) || home == :loose end
    if n.is_a?(Prism::CallNode) && %i[define_singleton_method alias_method define_method].include?(n.name) then (n.arguments&.arguments || []).grep(Prism::SymbolNode).each { loose << _1.unescaped } end
    inner = case n when Prism::ModuleNode then :loose when Prism::ClassNode then :class when Prism::CallNode then n.name == :refine ? :loose : home else home end
    n.compact_child_nodes.each { q << [_1, inner] }
  end
end
pr = S::Project.open(app); pr.reading(JSON.parse(File.read(".sigfactory/facts.json")).dig("libraries", "loaded") & S::Signatures::STANDARD_LIBRARIES.to_a)
owner = ->(path, line) { q = [[Prism.parse(texts[path]).value, []]]; best = nil; while (n, nest = q.pop); if (n.is_a?(Prism::ClassNode) || n.is_a?(Prism::ModuleNode)) then nest += [n.constant_path.slice]; end; side = (best = [nest.join("::"), !n.receiver.nil?]) if n.is_a?(Prism::DefNode) && line.between?(n.location.start_line, n.location.end_line); n.compact_child_nodes.each { q << [_1, nest] }; end; best }
rows = added.uniq.map do |path, line, type, face|
  arms = S::Results.arms(type.sub(/\A\((.*)\)\z/m, '\1')).flat_map { |a| a == "self" ? [owner.(path, line).then { |o, single| single ? "singleton(::#{o})" : "::#{o}" }] : [a] }
  { path:, line:, face:, arms:, names: needs.fetch(face) }
end
asked = rows.flat_map { |r| r[:arms].map { |a| [a, r[:names]] } }.uniq
File.write("ask.json", JSON.dump(asked))
File.write("ask.rb", <<~'R')
  Rails.application.eager_load!; ActiveRecord::Base.descendants.each { _1.define_attribute_methods rescue nil }
  every = ObjectSpace.each_object(Module).to_a
  own = ->(m, name) { every && (m.method_defined?(:method_missing) || m.private_method_defined?(:method_missing)) && ![BasicObject, Object, Kernel].include?(m.instance_method(:method_missing).owner) }
  says = JSON.parse(File.read("ask.json")).map do |arm, names|
    base = case arm when "nil" then NilClass when /\A"/ then String when /\A:[a-z"]/ then Symbol when /\A-?\d/ then Integer when "true", "false", "bool" then TrueClass
           when /\Asingleton\(::(.*)\)\z/ then Object.const_get($1).singleton_class when /\A\[/ then Array when /\A\{/ then Hash when /\A::([\w:]+)/ then (Object.const_get($1) rescue nil) end
    below = base.nil? ? [] : every.select { |m| m.is_a?(Class) && m <= base }
    can = base.nil? || base == Object || below.any? { |m| names.all? { |n| m.public_method_defined?(n) } || own.(m, nil) && !(m < ActiveRecord::Base && !(names.any? { |n| m.public_method_defined?(n) })) }
    [arm, names, can]
  end
  puts "SAYS " + JSON.dump(says)
R
out, = Bundler.with_unbundled_env { ENV.delete("BUNDLE_GEMFILE"); Open3.capture2e({ "RAILS_ENV" => "test" }, "bin/rails", "runner", "ask.rb") }; says = JSON.parse(out[/^SAYS (.*)$/, 1] || abort(out)).to_h { |a, n, c| [[a, n], c] }
File.delete("ask.rb", "ask.json")
rows.each do |r|
  t = texts[r[:path]]; lines = S::Reassigned.scan(t).lines | S::NextValues.scan(t).lines
  lost = pr.calls([r[:path]]).select { _1.line == r[:line] && _1.reached.any? }.any? { |c| c.arguments.any? { |_, type| type == "untyped" } }
  why = if lines.include?(r[:line]) then "the rounds take the argument as untyped (a local or a block the checker does not follow)"
        elsif lost then "the rounds take the argument as untyped (another overload)"
        elsif (n = r[:names].find { loose.include?(_1) }) then "some object may answer #{n}"
        elsif (a = r[:arms].find { says[[_1, r[:names]]] }) then "#{a} or a class below it answers" end
  puts "#{why ? "AWAY " : "STAYS"} #{File.basename(r[:path], ".rb")}:#{r[:line]} #{r[:arms].join(" | ")[0, 80]} -> #{r[:names].join(", ")}#{": #{why}" if why}"
end
