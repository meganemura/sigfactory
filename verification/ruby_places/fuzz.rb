# ruby fuzz.rb ROWS.json [REGEX]  prints calls that break the claim of a row
require "json"; require "bigdecimal"; require "date"; require "pathname"; require "set"; require "tmpdir"; require "ipaddr"; require "timeout"; require "delegate"; require "stringio"
srand 1
def obj(**h) = Class.new { h.each { |n, v| define_method(n) { |*| v } } }.new
def mm(n, v) = Class.new { define_method(:respond_to_missing?) { |m, p = false| m == n }; define_method(:method_missing) { |m, *a| m == n ? v : super(m, *a) } }.new
class SStr < String; end; class SArr < Array; end; class SHash < Hash; end; class SRange < Range; end
class Num < Numeric; def coerce(o) = [o.to_f, 2.0]; def to_int = 1; end
class Zone; def utc_to_local(t) = t + 32400; def local_to_utc(t) = t - 32400; end
# A quantity that is no Numeric, as ActiveSupport::Duration is.
class Dur < SimpleDelegator; def coerce(o) = [o, __getobj__]; end
V = {
 "BasicObject" => -> { BasicObject.new }, "Object" => -> { Object.new }, "nil" => -> { nil }, "false" => -> { false }, "true" => -> { true },
 **[0,1,-1,2,3,8,10,16,100,-100,2**64,1.0,0.0,-0.5,1.9,Float::NAN,Float::INFINITY,1/2r,2r,Complex(1,0),Complex(1,1),BigDecimal("2")].to_h { |n| [n.inspect, -> { n }] },
 **["","a","A","1","1.5","0x1","jan","+09:00","UTC","Z","UTF-8","r","w","SET","root","%s","a-c","^a",".","sample","C","m","\n","2026-01-02 03:04:05","\xff","x","utf-8:utf-8"].flat_map { |s| [["#{s.inspect}", -> { +s }], ["to_str #{s.inspect}", -> { obj(to_str: +s) }], ["mm to_str #{s.inspect}", -> { mm(:to_str, +s) }]] }.to_h,
 "SStr" => -> { SStr.new("a") }, "SArr" => -> { SArr[1] }, "SHash" => -> { SHash.new }, "SRange" => -> { SRange.new(0, 1) },
 **%i[a SET CUR END DATA HOLE x begin utf_8 r].to_h { |s| [s.inspect, -> { s }] },
 **[1,0,-1,2].flat_map { |i| [["to_int #{i}", -> { obj(to_int: i) }], ["to_i #{i}", -> { obj(to_i: i) }], ["to_r #{i}", -> { obj(to_r: i.to_r) }], ["to_r+to_int #{i}", -> { obj(to_r: i.to_r, to_int: i) }], ["to_f #{i}", -> { obj(to_f: i.to_f) }], ["mm to_int #{i}", -> { mm(:to_int, i) }]] }.to_h,
 "coerce [1,1]" => -> { obj(coerce: [1, 1]) }, "coerce [7,2]" => -> { obj(coerce: [7, 2]) }, "coerce [1r,2r]" => -> { obj(coerce: [1r, 2r]) }, "coerce [0,5]"=>->{obj(coerce: [0,5])}, "coerce+*" => -> { obj(coerce: [7r, 2r], "*": 2r) }, "coerce+abs" => -> { obj(coerce: [1r, 1/2r], abs: 1/2r) }, "abs" => -> { obj(abs: 1/2r) }, "mm coerce" => -> { mm(:coerce, [7, 2]) },
 "Num" => -> { Num.new }, "Dur 2" => -> { Dur.new(2) }, "Dur 0.5" => -> { Dur.new(0.5) }, "divmod" => -> { obj(divmod: [1, 0]) }, "divmod+to_r" => -> { obj(divmod: [1, 0], to_r: 1r) }, "+ -" => -> { obj("+": 1, "-": 1, "<=>": 1) },
 "-@" => -> { obj(:-@ => 1, "*": 1) },
 **["/tmp", ".", "sample", "a"].flat_map { |s| [["to_path #{s}", -> { obj(to_path: s) }], ["mm to_path #{s}", -> { mm(:to_path, s) }]] }.to_h, "Pathname" => -> { Pathname(".") },
 "[]" => -> { [] }, "[1]" => -> { [1] }, "[['a',1]]" => -> { [["a", 1]] }, "['.']" => -> { ["."] }, "[nil]" => -> { [nil] }, "[/a/]"=>->{[/a/]}, "{}" => -> { {} }, "{a: 1}" => -> { { a: 1 } }, "{'a'=>'b'}" => -> { { "a" => "b" } }, "Set[]" => -> { Set[] }, "Set[1]" => -> { Set[1] },
 "to_ary []" => -> { obj(to_ary: []) }, "to_ary [1]" => -> { obj(to_ary: [1]) }, "to_ary nil" => -> { obj(to_ary: nil) }, "mm to_ary" => -> { mm(:to_ary, [1]) }, "to_a" => -> { obj(to_a: [1]) }, "to_hash {}" => -> { obj(to_hash: {}) }, "to_hash" => -> { obj(to_hash: { a: 1 }) }, "to_h" => -> { obj(to_h: { a: 1 }) }, "to_proc" => -> { obj(to_proc: proc { 1 }) },
 "to_str nil" => -> { obj(to_str: nil) }, "to_str 1" => -> { obj(to_str: 1) }, "to_hash nil" => -> { obj(to_hash: nil) }, "to_int nil" => -> { obj(to_int: nil) }, "to_s nil" => -> { obj(to_s: nil) }, "to_s 1" => -> { obj(to_s: 1) }, "hash nil" => -> { obj(hash: nil) }, "hash 'a'" => -> { obj(hash: "a") }, "hash big" => -> { obj(hash: 2**70) }, "hash 1.5" => -> { obj(hash: 1.5) }, "to_ary 1" => -> { obj(to_ary: 1) },
 **[0..1, 1.., ..1, nil..nil, "a".."b", 0.0..1.0, 1...1, 5..1].to_h { |r| [r.inspect, -> { r }] }, "arithseq" => -> { (0..3) % 2 }, "arithseq step" => -> { 0.step(3, 1) }, "duck range" => -> { obj(begin: 0, end: 1, exclude_end?: false) }, "duck range mm" => -> { r = 0..1; Class.new { define_method(:respond_to_missing?) { |m, p = false| %i[begin end exclude_end?].include?(m) }; define_method(:method_missing) { |m, *a| r.public_send(m, *a) } }.new }, "duck range float" => -> { obj(begin: 0.0, end: 1.0, exclude_end?: false) }, "duck range nil" => -> { obj(begin: 0, end: nil, exclude_end?: false) },
 "/a/" => -> { /a/ }, "/(?<x>a)/" => -> { /(?<x>a)/ }, "to_regexp" => -> { obj(to_regexp: /a/) }, "=~" => -> { obj("=~": 0) }, "===" => -> { obj("===": true) }, "==" => -> { obj("==": true) }, "eql?" => -> { obj("eql?": true, hash: 1) }, "<=>" => -> { obj("<=>": 0) }, "== raises" => -> { Class.new { def ==(o) = o.nope }.new },
 "each" => -> { Class.new { def each = yield(1) }.new }, "Enumerable" => -> { Class.new { include Enumerable; def each = yield(1) }.new }, "enumerator" => -> { [1].each }, "lazy" => -> { [1].lazy }, "size+include?" => -> { obj(size: 1, include?: true, each: 1, empty?: false, superset?: true) },
 "proc" => -> { proc { 1 } }, "Method" => -> { 1.method(:+) }, "String" => -> { String }, "Struct" => -> { Struct.new(:a, :b).new(1, 2) }, "Data" => -> { Data.define(:a).new(a: 1) },
 "Time" => -> { Time.at(0) }, "Date" => -> { Date.new(2026, 1, 2) }, "DateTime" => -> { DateTime.new(2026, 1, 2) }, "Zone" => -> { Zone.new }, "Encoding" => -> { Encoding::UTF_8 }, "Binary" => -> { Encoding::BINARY }, "File" => -> { File.open("/dev/null") }, "to_io" => -> { obj(to_io: File.open("/dev/null")) }, "StringIO" => -> { StringIO.new(+"a") }, "MatchData" => -> { /a/.match("a") }, "Random" => -> { Random.new(1) }, "Dir" => -> { Dir.new(".") }, "Stat"=>->{File.stat(".")}, "IPAddr" => -> { IPAddr.new("10.0.0.1") }, "to_time" => -> { obj(to_time: Time.at(0)) }, "to_sym" => -> { obj(to_sym: :a) },
}
R = {
 "String" => ["", "a", "abc", "a,b c1", "%s", "\xff\x00", "12"].flat_map { |s| [-> { +s }, -> { s.dup.freeze }] } + [-> { SStr.new("abc") }],
 "Symbol" => [-> { :"" }, -> { :abc }], "Integer" => [0, 1, 3, -7, 2**70].map { |n| -> { n } }, "Float" => [0.0, 1.5, -2.5, Float::NAN, Float::INFINITY].map { |n| -> { n } }, "Rational" => [0r, 3/2r, -7/3r].map { |n| -> { n } },
 "Array" => [-> { [] }, -> { [1] }, -> { [1, "a", nil] }, -> { [[1, 2], ["a", :b]] }, -> { [1, 2, 3].freeze }, -> { [].freeze }, -> { SArr[1, 2] }],
 "Hash" => [-> { {} }, -> { { a: 1, "b" => [2] } }, -> { {}.freeze }, -> { { a: 1 }.freeze }, -> { {}.compare_by_identity }, -> { { a: 1 }.compare_by_identity }, -> { Hash.new { |h, k| k.nope } }, -> { (1..20).to_h { [_1, 1] } }, -> { SHash[{ a: 1 }] }],
 "Range" => [1..3, "a".."c", 1.., ..3, 3..1, nil..nil, 1.0..2.0, 1...1, "b".."a"].map { |r| -> { r } } + [-> { SRange.new(1, 2) }],
 "Set" => [-> { Set.new }, -> { Set[1, "a"] }, -> { Set[1].freeze }], "Regexp" => [//, /a(?<x>.)?/, /b/].map { |r| -> { r } },
 "MatchData" => [-> { /a(?<x>.)?/.match("ab") }, -> { /(a)?/.match("") }, -> { //.match("") }], "Time" => [-> { Time.at(0) }, -> { Time.new(2026, 1, 2, 3, 4, 5, "+09:00") }, -> { Time.now.utc }, -> { Time.at(0).utc.freeze }],
 "File" => [-> { File.open("rw", "w+") }, -> { File.open("rw", "w+").tap { |f| f << "ab\ncd\n"; f.rewind } }], "NilClass" => [-> { nil }], "TrueClass" => [-> { true }]
}
R["IO"] = R["File"]
POOL = [0, 1, -1, 3, 100, -100, 1.5, "", "a", "zz", "jan", "r", "w+", "UTF-8", ".", "/tmp", "/", "sample", nil, false, :a, /a/, [], [1], {}, 0..1, 5..9, "\n"]
B = { "none" => nil, "one" => proc { |*| 1 }, "break" => :break }
IFACE = { "::_ToInt" => %i[to_int], "::_ToStr" => %i[to_str], "::_ToPath" => %i[to_path], "::_ToIO" => %i[to_io], "::_ToAry" => %i[to_ary], "::_ToHash" => %i[to_hash], "::_Range" => %i[begin end exclude_end?], "::Time::_Timeout" => %i[divmod], "::String::_MatchAgainst" => %i[=~], "::Regexp::_ToRegexp" => %i[to_regexp] }
def fits?(row, v)
  return false if BasicObject === v && !(Object === v) && !(Dur === v)
  # A value that answers by method_missing is refused by design, so count it as fitting.
  return row["passes"].include?("nil") if nil.equal?(v)
  return true if false.equal?(v) && row["passes"].include?("false")
  row["asks"].all? { |a| a.split(" | ").any? { |t| t = t.sub(/\[.*/, ""); IFACE[t] ? IFACE[t].all? { |m| v.respond_to?(m) } : t =~ /\A::[A-Z]/ ? Object.const_get(t) === v : t == "0" ? v == 0 : v.respond_to?(t) } }
end
def run(row, out)
  name = row["method"]; owner, sep, meth = name.match(/\A::(\w+)([.#])(.+)\z/).captures
  rec = sep == "." ? [-> { Object.const_get(owner) }] : owner == "Kernel" ? [-> { Object.new }] : R.fetch(owner)
  n = 0; seen = {}
  row["shapes"].each do |shape|
    count = shape.to_i; blk = shape.end_with?("&") ? %w[one break] : %w[none]
    fills = count == 1 ? [[]] : count == 2 ? POOL.map { [_1] } : Array.new(90) { Array.new(count - 1) { POOL.sample } }
    rs = count == 1 ? rec : rec.size > 4 ? rec.first(5) : rec
    V.each do |vn, vm|
      fit = fits?(row, vm.call)
      next if fit && !row["any"]
      rs.each_with_index { |r, ri| fills.each { |f| blk.each { |b|
        n += 1
        begin
          v = vm.call; args = f.map { String === _1 ? +_1 : _1 }; args.insert(row["place"], v)
          o = r.call
          begin
            b == "none" ? o.__send__(meth, *args) : b == "one" ? o.__send__(meth, *args) { |*| 1 } : o.__send__(meth, *args) { |*| break }
            next if row["any"]
            k = [shape, vn]; next if seen[k]; seen[k] = 1
            out.puts JSON.generate(kind: "RAN", row: "#{name}/#{row["place"]}", asks: row["asks"], passes: row["passes"], shape:, value: vn, rec: ri.to_s + (o.inspect[0, 20] rescue "?"), others: f.inspect, block: b)
          rescue NoMethodError, TypeError => e
            next unless row["any"]
            k = [shape, vn]; next if seen[k]; seen[k] = 1
            out.puts JSON.generate(kind: "RAISED", row: "#{name}/#{row["place"]}", shape:, value: vn, rec: ri, e: e.message[0, 70])
          end
        rescue StandardError, NotImplementedError, SystemStackError, NoMemoryError
        end
        GC.start if n % 400 == 0 && %w[File IO Dir].include?(owner)
      } } }
    end
    out.puts JSON.generate(kind: "N", row: name, n:); n = 0; out.flush
  end
end
rows = JSON.parse(File.read(ARGV[0]))["places"].reject { %w[::IO#ioctl ::IO#fcntl].include?(_1["method"]) }.select { "#{_1["method"]}/#{_1["place"]}".match?(Regexp.new(ARGV[1] || "")) }
total = 0; lost = []; found = []
Dir.mktmpdir(nil, "/tmp/v2") do |dir|
  q = Queue.new; rows.each { q << _1 }; q.close
  Array.new(2) { |t| Thread.new { while (row = q.pop)
    sub = File.join(dir, "#{t}-#{q.size}"); Dir.mkdir(sub)
    rd, wr = IO.pipe
    pid = fork { rd.close; Process.setrlimit(:AS, 3 << 30); [$stdin, $stdout, $stderr].each { _1.reopen(File::NULL, "r+") }; Dir.chdir(sub); File.write("sample", "ab\ncd\n"); run(row, wr); wr.puts '{"kind":"END"}'; wr.flush; exit!(0) }
    wr.close; text = +""
    begin; Timeout.timeout(15) { while (l = rd.gets) do text << l end }; rescue Timeout::Error; Process.kill(:KILL, pid); end
    Process.wait(pid); rd.close
    ls = text.lines.filter_map { JSON.parse(_1) rescue nil }
    lost << "#{row["method"]}/#{row["place"]}" unless ls.last&.fetch("kind") == "END"
    ls.each { |l| l["kind"] == "N" ? total += l["n"] : l["kind"] == "END" ? nil : found << l }
  end } }.each(&:join)
end
found.group_by { [_1["kind"], _1["row"], _1["asks"], _1["passes"]] }.sort_by { _1.first.first(2).join }.each { |(k, r, a, p), ls| puts "#{k} #{r} #{a&.join} #{p&.join(",")}"; ls.group_by { _1["value"] }.each { |v, x| y = x[0]; puts "    #{v}  shapes #{x.map { _1["shape"] }.uniq.join(",")} on #{y["rec"]} with #{y["others"]} #{y["block"]} #{y["e"]}" } }
puts "ruby #{RUBY_VERSION} rows #{rows.size} calls #{total} lost #{lost.inspect}"
