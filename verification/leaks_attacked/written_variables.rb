# Reading::Writes over a file: does it find each write of @v / @色 that Prism shows?
dir = ARGV[0]; $LOAD_PATH.unshift "#{dir}/lib"; require "sigfactory"; require "sigfactory/reading"; require "tmpdir"
KINDS = [Prism::InstanceVariableWriteNode, Prism::InstanceVariableTargetNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode]
W = ["V = nil", "V=nil", "V \\\n = nil", "V ||= nil", "V &&= nil", "V += 1", "V\t= nil", "a, V = 1, nil", "V, a = 1", "*V, a = 1, 2", "(a, V), b = 1", "begin; rescue => V; end", "begin; rescue =>V; end", "begin; rescue =>\tV; end", "begin; rescue => \\\n V; end", "begin; rescue =>\n V; end", "begin; rescue E => V; end", "for V in [1]; end", "for a, V in [1]; end", "for V \\\n in [1]; end", "for V\tin [1]; end", "V **= 2", "V <<= 2", "V, = 1", "V = V = 1", "V ,a = 1", "V \\\n , a = 1", "V \\\n\\\n = 1"]
P = { body: "class C\n def m\n  %s\n end\nend", default: "class C\n def m(x = (%s))\n end\nend", kw: "class C\n def m(x: (%s))\n end\nend", receiver: "class C\n O = 1\n def (%s; O).m\n end\nend", cbody: "class C\n %s\nend", sclass: "class C\n class << (%s; self)\n  def z = 1\n end\nend", superc: "class C\n class D < (%s; Object)\n end\nend", modpath: "class C\n module (%s; Object)::E\n end\nend", block: "class C\n def m = [1].each { |x| %s }\nend", bdefault: "class C\n def m = [1].each { |x, y = (%s)| x }\nend", lam: "class C\n def m = ->(x = (%s)) { x }\nend", interp: "class C\n def m = \"\#{%s}\"\nend", heredoc: "class C\n def m = <<~T\n  a\#{%s}\n T\nend", string: "class C\n def m = instance_eval('%s')\nend", casei: "class C\n def m(a)\n case a\n in x if (%s) then 1\n else 2 end\n end\nend", end_: "END { %s }", undefd: "class C\n def m = defined?(%s)\nend", optblk: "class C\n define_method(:q) { |x = (%s)| x }\nend", smod: "module (%s; Object)::F; end", cpath: "class (%s; Object)::G < Object; end" }
n = miss = err = 0; skipped = 0
Dir.mktmpdir do |d|
  classes = Sigfactory::Reading::Classes.new({}, constants: Set.new, later: Set.new, others: Set.new, values: {}, loaded: [], compiled: [])
  %w[@v @色 @item数 @é @V].each_with_index do |v, vi| W.each_with_index { |w, i| P.each { |k, t|
    text = t.gsub("%s") { w.gsub("V") { v } }; pr = Prism.parse(text)
    unless pr.success? then skipped += 1; next end
    q = [pr.value]; q.each { q.concat(_1.compact_child_nodes) }
    next (skipped += 1) unless k == :string || q.any? { |x| KINDS.include?(x.class) && x.name == v.to_sym }
    f = "#{d}/#{vi}_#{i}_#{k}.rb"; File.write(f, text); n += 1
    begin
      ws = Sigfactory::Reading::Writes.new(classes, Sigfactory::Reading::Sources.new, paths: [f], own: Set[f]).of(v.to_sym)
      (miss += 1; puts "MISS #{v} #{k}: #{w.inspect}" if vi < 2) if ws.empty? && k != :undefd
    rescue => e then err += 1; puts "ERR #{v} #{k} #{w.inspect} #{e.class} #{e.message[0, 100]}" if err < 5 end } } end
end
puts "n #{n} miss #{miss} err #{err} skipped #{skipped}"
