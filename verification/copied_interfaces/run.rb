# frozen_string_literal: true

# An agent copies a line with the name of a generated interface into a file
# of its own under sig/. Each form is a small plain project: its code, the
# line copied after a first `rbs`, and what Ruby gives. Prints what each
# checkout writes before and after, what `check` says, and whether a second
# `rbs`, `check --frozen` and `untyped` agree with it.
#   bundle exec ruby -W0 run.rb CHECKOUT [CHECKOUT...]   (ONLY=word)
require "tmpdir"
require "fileutils"
require "open3"
require "json"
Form = Struct.new(:code, :line, :ruby, :later, :edit, keyword_init: true)
N = "::Sigfactory::_Needs_"
line = ->(text) { "class Desk\n#{text.lines.map { "  #{_1}" }.join}\nend\n" }
BASES = "class Base\n  def name = 1\nend\nclass Book < Base\n  def title = 1\nend\nclass Shelf\n  def get = Book.new\nend\nclass Desk\n  def show(book) = book.title.to_s\n  def list(book) = book.title.to_s\n  def other(book) = book.title.to_s\nend\n"
SHELF = "class Shelf\n  def get: () -> ::Base\nend\nclass Desk\n  def list: (#{N}title book) -> ::String\nend\n"
CLASH = "class Base\n  def name = 1\nend\nclass Book < Base\n  def valid_p = 1\n  def valid? = true\nend\nclass Shelf\n  def get = Book.new\nend\nclass Desk\n  def show(v) = v.valid_p.to_s\n  def list(v) = v.valid_p.to_s\nend\n"
HELD = "class Shelf\n  def get: () -> ::Base\nend\nclass Desk\n  def list: (#{N}valid_p v) -> ::String\nend\n"
LATE = "class Late\n  def ask(v) = v.valid?.to_s\n  def other(v) = v.valid?.to_s\nend\n"
FORMS = {
  "right" => Form.new(code: "class Desk\n  def show(book) = book.title.to_s\n  def list(book, count) = [book.title, count].inspect\nend\n", line: line.("def list: (#{N}title book, ::Integer count) -> ::String")),
  # The value goes on into a variable or a result.
  "kept" => Form.new(code: "class Desk\n  def initialize(v)\n    @v = v\n    v.to_i\n  end\n  def has = @v ? 1 : nil\n  def same = @v\n  def show(v) = v.to_i\nend\n", line: line.("def initialize: (#{N}to_i v) -> void"), ruby: "p Desk.new(nil).has, Desk.new(nil).same"),
  "kept_or" => Form.new(code: "class Desk\n  def initialize(v)\n    @v = v\n    v.to_i\n  end\n  def has = @v || 'none'\n  def asked = @v.nil? ? nil : 1\n  def case_of\n    case @v\n    when nil then nil\n    else 1\n    end\n  end\n  def show(v) = v.to_i\nend\n", line: line.("def initialize: (#{N}to_i v) -> void"), ruby: "p Desk.new(nil).has, Desk.new(nil).asked, Desk.new(nil).case_of"),
  "kept_more" => Form.new(code: "Book = Struct.new(:title, :price)\nclass Desk\n  def initialize(book)\n    @book = book\n    book.title.to_s\n  end\n  def cost = @book.price\n  def show(book) = book.title.to_s\nend\nclass Clerk\n  def go = Desk.new(Book.new('a', 1)).cost\nend\n", line: line.("def initialize: (#{N}title book) -> void"), ruby: "p Clerk.new.go"),
  "body" => Form.new(code: "class Desk\n  def list(v)\n    n = v.to_i\n    n.zero? && pick(v)\n  end\n  def pick(v) = v ? 1 : nil\n  def show(v) = v.to_i\nend\nclass Clerk\n  def go = Desk.new.list(nil)\nend\n", line: line.("def list: (#{N}to_i v) -> untyped"), ruby: "p Desk.new.pick(nil), Clerk.new.go"),
  "body_pass" => Form.new(code: "class Desk\n  def list(v)\n    v.to_i\n    give(v)\n  end\n  def show(v) = v.to_i\n  private\n  def give(x) = x\nend\nclass Clerk\n  def go = Desk.new.list(nil)\nend\n", line: line.("def list: (#{N}to_i v) -> untyped"), ruby: "p Desk.new.send(:give, nil)"),
  "sum" => Form.new(code: "class Desk\n  def initialize(v)\n    @v = v\n    v.to_i\n  end\n  def add = 1 + @v\n  def join = [1, @v].max\n  def text = \"a\" + @v\n  def times = [1] * @v\n  def show(v) = v.to_i\nend\n", line: line.("def initialize: (#{N}to_i v) -> void"), ruby: "p Desk.new(1.5).add, Desk.new(1.5).join; p Desk.new('x').times rescue p $!.class; p Desk.new(',').instance_eval { [1, 2] * ',' }, Desk.new(',').times"),
  "given" => Form.new(code: "class Desk\n  def list = nil\n  def hand(v) = v.to_i\n  def go = hand(Object.new)\n  def show(v) = v.to_i\nend\n", line: line.("def hand: (#{N}to_i v) -> ::Integer"), ruby: "Desk.new.go rescue p $!.class"),
  # A caller that refutes the interface of the other parameter.
  "refuted" => Form.new(code: "class Desk\n  def show(book) = book.title.to_s\n  def list(book, count) = [book.title, count].inspect\nend\nclass Clerk\n  def go = Desk.new.show(1)\nend\n", line: line.("def list: (#{N}title book, ::Integer count) -> ::String")),
  "refuted_there" => Form.new(code: "class Desk\n  def show(book) = book.title.to_s\n  def list(book, count) = [book.title, count].inspect\nend\nclass Clerk\n  def go(on) = Desk.new.list(on ? 1 : nil, 1)\nend\n", line: line.("def list: (#{N}title book, ::Integer count) -> ::String")),
  "hands_on" => Form.new(code: "class Desk\n  def show(book)\n    book.title.to_s\n    price(book) if rand > 2\n  end\n  def price(book) = book.price\n  def list(book, count)\n    show(book)\n    price(book)\n    count\n  end\nend\n", line: line.("def list: (#{N}price_and_title book, ::Integer count) -> ::Integer")),
  # The words of two sets are alike.
  "alike" => Form.new(code: "class Desk\n  def show(v) = v.valid_p.to_s\n  def list(v) = v.valid_p.to_s\nend\n", line: line.("def list: (#{N}valid_p v) -> ::String"), later: "class Late\n  def ask(v) = v.valid?.to_s\nend\n"),
  "alike_gone" => Form.new(code: "class Desk\n  def show(v) = v.valid?.to_s\n  def list(v) = v.valid_p.to_s\nend\n", line: line.("def list: (#{N}valid_p_2 v) -> ::String"), edit: ["def show(v) = v.valid?.to_s", "def show(v) = 1"]),
  "changed" => Form.new(code: "class Desk\n  def show(v) = v.title.to_s\n  def list(v) = v.title.to_s\nend\n", line: line.("def list: (#{N}title v) -> ::String"), edit: ["v.title.to_s", "[v.price, v.title].to_s"]),
  "operators" => Form.new(code: "class Desk\n  def show(v) = [v[1], v <=> 2, v.a = 3, v.go!, (v << 1)].to_s\n  def list(v) = [v[1], v <=> 2, v.a = 3, v.go!, (v << 1)].to_s\nend\n", line: "COPY list"),
  "class_and" => Form.new(code: "class Desk\n  def show(v) = [v.title, v.price, v.size, v.name, v.count].to_s\n  def list(v) = [v.title, v.price, v.size, v.name, v.count].to_s\nend\n", line: "COPY list"),
  "flag" => Form.new(code: "class Desk\n  def show(v, flag) = flag ? v.title : 1\n  def list(v, flag) = flag ? v.title : 1\nend\n", line: line.("def list: (#{N}title v, true flag) -> untyped\n  | (untyped v, untyped flag) -> untyped")),
  "body_alone" => Form.new(code: "class Desk\n  def show(v)\n    v.title\n    v.is_a?(String) ? v.upcase : 1\n  end\n  def list(v)\n    v.title\n    v.is_a?(String) ? v.upcase : 1\n  end\nend\n", line: "COPY list"),
  "comment" => Form.new(code: "class Desk\n  def show(v) = v.title.to_s\n  def list(v) = v.title.to_s\nend\n", line: "# #{N}title is what list takes.\nclass Desk\nend\n"),
  "unknown" => Form.new(code: "class Desk\n  def show(v) = v.title.to_s\n  def list(v) = v.title.to_s\nend\n", line: line.("def list: (#{N}price v) -> ::String")),
  "returned" => Form.new(code: "class Desk\n  def pick(v)\n    v.to_i\n    v\n  end\n  def has = pick(nil) ? 1 : nil\n  def show(v) = v.to_i\nend\n", line: line.("def pick: (#{N}to_i v) -> #{N}to_i"), ruby: "p Desk.new.has"),
  # The line that sigfactory wrote, copied as it is.
  "kept_copy" => Form.new(code: "class Desk\n  def initialize(v)\n    @v = v\n    v.to_i\n  end\n  def has = @v || %(none)\n  def case_of\n    case @v\n    when nil then nil\n    else 1\n    end\n  end\n  def show(v) = v.to_i\nend\n", line: "COPY initialize", ruby: "p Desk.new(nil).has, Desk.new(nil).case_of"),
  "kept_copy_more" => Form.new(code: "class Desk\n  def initialize(book)\n    @book = book\n    book.title.to_s\n  end\n  def cost = @book.price\n  def sum = 1 + @book\n  def show(book) = book.title.to_s\nend\n", line: "COPY initialize"),
  # The same line with an interface of the author own, which main reads too.
  "kept_own" => Form.new(code: "class Desk\n  def initialize(v)\n    @v = v\n    v.to_i\n  end\n  def case_of\n    case @v\n    when nil then nil\n    else 1\n    end\n  end\n  def cost = @v.price\nend\n", line: "interface _Num\n  def to_i: (?) -> untyped\nend\nclass Desk\n  def initialize: (_Num v) -> void\nend\n", ruby: "p Desk.new(nil).case_of"),
  "listed_name" => Form.new(code: "class Desk\n  def show(v) = v.valid_p.to_s\n  def list(v) = v.valid_p.to_s\nend\n", line: line.("def list: (#{N}valid_p v) -> ::String"), later: "class Late\n  def initialize(v)\n    v.valid?.to_s\n  end\nend\n"),
  "no_file" => Form.new(code: "class Desk\n  def show(v) = v.title.to_s\n  def list(v) = v.title.to_s\nend\n", line: line.("def list: (#{N}title v) -> ::String"), later: :gone),
  # A caller whose value may have the methods takes the interface of show away. It hands the value to the copied line too, on another line or on the same one.
  "doubt" => Form.new(code: BASES + "class Clerk\n  def go\n    Desk.new.show(Shelf.new.get)\n  end\nend\n", line: SHELF),
  "doubt_two_lines" => Form.new(code: BASES + "class Clerk\n  def go\n    Desk.new.show(Shelf.new.get)\n    Desk.new.list(Shelf.new.get)\n  end\nend\n", line: SHELF),
  "doubt_one_line" => Form.new(code: BASES + "class Clerk\n  def go\n    [Desk.new.show(Shelf.new.get), Desk.new.list(Shelf.new.get)]\n  end\nend\n", line: SHELF),
  "doubt_name" => Form.new(code: BASES.gsub("def list(book)", "def self.show(book)") + "class Clerk\n  def go\n    [Desk.new.show(Shelf.new.get), Desk.show(Shelf.new.get)]\n  end\nend\n", line: SHELF.sub("def list", "def self.show")),
  # Two sets of methods are spelled alike, and a caller that may lack the methods hands its value to one of them.
  "clash_new" => Form.new(code: CLASH, line: HELD, later: LATE + "class Clerk\n  def go\n    Late.new.ask(Shelf.new.get)\n  end\nend\n"),
  "clash_held" => Form.new(code: CLASH, line: HELD, later: LATE + "class Clerk\n  def go\n    Desk.new.show(Shelf.new.get)\n  end\nend\n"),
  "clash_line" => Form.new(code: CLASH, line: HELD, later: LATE + "class Clerk\n  def go\n    [Late.new.ask(Shelf.new.get), Desk.new.list(Shelf.new.get)]\n  end\nend\n"),
  "clash_one" => Form.new(code: CLASH, line: HELD, later: "class Late\n  def ask(a, b) = [a.valid?, b.valid_p].to_s\nend\nclass Clerk\n  def go\n    Late.new.ask(Shelf.new.get, Book.new)\n  end\n  def back\n    Late.new.ask(Book.new, Book.new)\n  end\nend\n"),
  "clash_other" => Form.new(code: CLASH, line: HELD, later: "class Late\n  def ask(a, b) = [a.valid?, b.valid_p].to_s\nend\nclass Clerk\n  def go\n    Late.new.ask(Book.new, Shelf.new.get)\n  end\nend\n"),
  "listed" => Form.new(code: "class Desk\n  def all(vs) = vs.map { |v| v ? 1 : nil }\n  def firsts(vs) = vs.each { |v| v.to_i }\n  def show(v) = v.to_i\n  def go = all([nil])\nend\n", line: line.("def all: (::Array[#{N}to_i] vs) -> untyped"), ruby: "p Desk.new.go")
}.freeze

def tool(checkout, dir, *args)
  Open3.capture2e({ "BUNDLE_GEMFILE" => "#{checkout}/Gemfile" }, "bundle", "exec", "ruby", "-W0", "-I#{checkout}/lib", "#{checkout}/exe/sigfactory", *args, chdir: dir)
end

def written(dir) = %w[desk _needs late clerk].to_h { |f| [f, File.exist?("#{dir}/sig/sigfactory/#{f}.rbs") ? File.read("#{dir}/sig/sigfactory/#{f}.rbs").lines.grep_v(/^\s*(#|end|$)/).map(&:strip) : []] }

def one(checkout, form)
  Dir.mktmpdir do |dir|
    put = ->(path, text) { FileUtils.mkdir_p(File.dirname("#{dir}/#{path}")) && File.write("#{dir}/#{path}", text) }
    put.("desk.gemspec", "Gem::Specification.new { |s| s.name = \"desk\"; s.version = \"0\"; s.summary = \"d\"; s.authors = [\"d\"] }\n")
    put.("Steepfile", "target :lib do\n  signature \"sig\"\n  check \"lib\"\nend\n")
    put.("config/sigfactory.rb", "Sigfactory.infer_types = true\n")
    put.("lib/desk.rb", form.code)
    out = [tool(checkout, dir, "rbs").first] if false
    tool(checkout, dir, "rbs")
    before = written(dir)
    copied = form.line.start_with?("COPY") ? "class Desk\n  #{before["desk"].select { _1.match?(/\Adef #{form.line.split.last}:|\A\|/) }.first(1).join("\n")}\nend\n" : form.line
    put.("sig/own.rbs", copied)
    put.("lib/desk.rb", form.code.gsub(*form.edit)) if form.edit
    form.later == :gone ? FileUtils.rm("#{dir}/sig/sigfactory/_needs.rbs") : (put.("lib/late.rb", form.later) if form.later)
    said, = tool(checkout, dir, "rbs")
    after = written(dir)
    checked, = tool(checkout, dir, "check")
    frozen, = tool(checkout, dir, "check", "--frozen")
    listed, = tool(checkout, dir, "untyped")
    tool(checkout, dir, "rbs")
    again = written(dir)
    rows = JSON.parse(File.read("#{dir}/.sigfactory/results.json"))
    typed = %w[methods variables parameters].flat_map { |k| rows[k].to_a.select { _1["type"].to_s != "" }.map { |r| "#{r.values_at("name", "method", "parameter").compact.join(".")}=#{r["type"]}" } }
    [copied, "  before #{before["desk"].grep(/def/).join(" ; ")} NEEDS #{before["_needs"].join(" ")}",
     "  after  #{after.values_at("desk", "late", "clerk").flatten.grep(/def|@|\|/).join(" ; ")} NEEDS #{after["_needs"].join(" ")}",
     "  typed  #{typed.join(" ; ")}", *("  AGAIN DIFFERS" if again != after), *("  FROZEN DIFFERS #{frozen[0, 300]}" if frozen != checked),
     *checked.lines.first(6).map { "  check: #{_1.strip[0, 220]}" }, *listed.lines.grep(/_Needs_/).map { "  listed: #{_1.strip[0, 200]}" }, *("  SAID #{said[-300..]}" if said.match?(/rror/))]
  end
end
only = ENV["ONLY"]
jobs = Queue.new
found = {}
FORMS.select { |n, _| only.nil? || only.split(",").include?(n) }.each { |n, f| ARGV.each { |c| jobs << [n, f, c] } }
jobs.close
Array.new(4) { Thread.new { while (n, f, c = jobs.pop); found[[n, c]] = begin; one(c, f); rescue StandardError => e; ["", "  #{e.class} #{e.message[0, 200]}"]; end; end } }.each(&:join)
FORMS.each do |name, form|
  next unless found.key?([name, ARGV.first])

  value = form.ruby ? Open3.capture2e("ruby", "-W0", "-e", "#{form.code}\n#{form.ruby}").first.lines.map(&:strip).join(", ") : "-"
  puts "== #{name}: Ruby #{value[0, 200]}"
  ARGV.each { |c| puts " #{File.basename(c)}", found[[name, c]].drop(1) }
end
