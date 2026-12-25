# frozen_string_literal: true

require "test_helper"
require "open3"
require "sigfactory/change"
require "sigfactory/typed_forms"

# What `sigfactory untyped --since REF` says of a change. Each form on the
# list is run as it is refused and as the message says to write it: the first
# has to be named, and the second has to have a whole type.
class TypedFormsTest < Minitest::Test
  # By form: the body of a class as an author wrote it, and as the finding
  # says to write it.
  PLAIN = {
    outside: ["def title(text) = JSON.parse(text)[\"title\"]", "def title(text) = String(JSON.parse(text)[\"title\"])"],
    outside_yaml: ["def title(text) = YAML.safe_load(text)[\"title\"]", "def title(text) = String(YAML.safe_load(text)[\"title\"])"],
    outside_number: ["def size(text) = Integer(JSON.parse(text)[\"size\"])", "def size(text) = Integer(String(JSON.parse(text)[\"size\"]))"],
    outside_kept: ["def initialize(text)\n    @data = JSON.parse(text)\n  end\n  def size = @data[\"size\"]", "def initialize(text)\n    data = JSON.parse(text)\n    @size = String(data[\"size\"])\n  end\n  def size = @size"],
    collected: ["def names\n    names = []\n    %w[a b].each { |name| names << name.upcase }\n    names\n  end", "def names = %w[a b].map { |name| name.upcase }"],
    collected_hash: ["def sizes\n    sizes = {}\n    %w[a b].each { |name| sizes[name.upcase] = name.size }\n    sizes\n  end", "def sizes = %w[a b].to_h { |name| [name.upcase, name.size] }"],
    computed: ["def self.pick(name) = \"a\".public_send(name)\n  def self.go = pick([:upcase, :size].sample)", "def self.pick(name)\n    case name\n    when :upcase then \"a\".upcase\n    else \"a\".downcase\n    end\n  end\n  def self.go = pick(:upcase)"],
    computed_load: ["def read(text) = Marshal.load(text)", "def read(text) = String(JSON.parse(text)[\"name\"])"]
  }.freeze

  def test_each_form_is_named_and_the_other_form_has_a_type
    project do |root|
      PLAIN.each { |form, (bad, _)| write(root, form, bad) }
      status, out, err = Shop.sigfactory(root, "untyped", "--since", "HEAD", "--json")
      assert_equal 1, status, err
      rows = out.lines.map { JSON.parse(_1) }
      PLAIN.each_key do |form|
        row = rows.find { _1["path"] == "lib/desk/#{form}.rb" }
        assert row, "#{form} is not named\n#{out}#{err}"
        assert_equal form.to_s[/\A[a-z]+/], row["form"], form
      end

      PLAIN.each { |form, (_, good)| write(root, form, good) }
      status, out, err = Shop.sigfactory(root, "untyped", "--since", "HEAD")
      assert_equal [0, ""], [status, out], err
      PLAIN.each_key do |form|
        written = File.read(File.join(root, "sig/sigfactory/desk/#{form}.rbs"))
        results = written.scan(/def \S+: \(.*\) \?\{ \(\?\) -> untyped \} -> (.+)$/).flatten
        refute_empty results, written
        assert_empty results.grep(/untyped/), written
      end
    end
  end

  # The same for what only an app shows: who calls a method, the values of a
  # request, and lengths of time.
  APP = {
    options: ["def self.limit(**options) = options[:limit]\n  def self.go = limit(limit: 3)", "def self.limit(limit:) = limit + 1\n  def self.go = limit(limit: 3)"],
    options_hash: ["def self.limit(options = {}) = options.fetch(:limit)\n  def self.go = limit(limit: 3)", "def self.limit(limit: 1) = limit + 1\n  def self.go = limit(limit: 3)"],
    shared_name: ["def call(order) = order.total\n  def self.go = new.call(Order.first!)", "def total_with_postage(order) = order.total\n  def self.go = new.total_with_postage(Order.first!)"],
    shared_name_kept: ["def self.call(order) = order.total\n  def self.go = call(Order.first!)", "def initialize(order)\n    @order = order\n  end\n  def call = @order.total\n  def self.go = new(Order.first!).call"],
    spread: ["def posted(order, postage:) = postage + 1\n  def chosen = { postage: 2 }\n  def parcel(order) = posted(order, **chosen)\n  def self.go = new.parcel(Order.first!)", "def posted(order, postage:) = postage + 1\n  def parcel(order) = posted(order, postage: 2)\n  def self.go = new.parcel(Order.first!)"],
    uncalled: ["def lonely(order) = order.total", "def lonely(order) = order.total\n  def self.go = new.lonely(Order.first!)"],
    duration: ["def wait = 2 * 5.minutes", "def wait = 5.minutes * 2"],
    outside: ["def phrase = params[:q]", "def phrase = String(params[:q])"],
    outside_text: ["def phrase = params[:q]", "def phrase = params[:q].to_s.strip"],
    outside_expect: ["def number = params.expect(:id)", "def number = String(params.expect(:id))"],
    outside_session: ["def phrase = session[:q]", "def phrase = String(session[:q])"],
    outside_nested: ["def note = params.require(:order).permit(:note)[:note]", "def note = String(params.require(:order).permit(:note)[:note])"],
    outside_said: ["def phrase = params[:q]", "def phrase\n    q = params[:q] #: String?\n    q&.strip\n  end"],
    outside_said_kept: ["def keep\n    @phrase = params[:q]\n    nil\n  end\n  def phrase = @phrase", "def keep\n    @phrase = params[:q] #: String?\n    nil\n  end\n  def phrase = @phrase"],
    outside_said_last: ["def phrase = session[:q]", "def phrase\n    params[:q] #: String\n  end"],
    outside_said_given: ["def phrase = params.fetch(:q)", "def phrase\n    q = params.fetch(:q) #: String\n    q\n  end"],
    outside_said_less: ["def note\n    row = JSON.parse(request.raw_post) #: Hash[String, untyped]\n    row[\"size\"]\n  end", "def note\n    row = JSON.parse(request.raw_post) #: { \"name\" => String?, \"size\" => Integer? }\n    row[\"size\"]\n  end"],
    commented: ["def phrase\n    count = Order.count #: String\n    count\n  end", "def phrase = String(Order.count)"],
    computed_prefix: ["def mark_as_paid = 1\n  def mark_as_open = 2\n  def mark_by(status) = public_send(\"mark_as_\#{status}\")\n  def self.go = new.mark_by(ENV.fetch(\"A\"))", "def mark_as_paid = 1\n  def mark_as_open = 2\n  def mark_by(status)\n    case status\n    when \"paid\" then mark_as_paid\n    when \"open\" then mark_as_open\n    else raise ArgumentError, \"no such status: \#{status}\"\n    end\n  end\n  def self.go = new.mark_by(ENV.fetch(\"A\"))"],
    computed: ["def pick(name) = Order.first!.public_send(name)\n  def self.go = new.pick(ENV.fetch(\"A\"))", "def pick(name)\n    order = Order.first!\n    case name\n    when \"note\" then order.note\n    else order.status\n    end\n  end\n  def self.go = new.pick(ENV.fetch(\"A\"))"]
  }.freeze

  def test_the_forms_of_an_app
    Dir.mktmpdir do |root|
      Shop.copy(root)
      File.write(File.join(root, "config/sigfactory.rb"), "\nSigfactory.infer_types = true\nSigfactory.check_templates = true\n", mode: "a")
      FileUtils.mkdir_p(File.join(root, "app/controllers"))
      commit(root)
      place = lambda do |side|
        APP.each do |form, sides|
          asked = form.to_s.start_with?("outside")
          name = "#{form.to_s.split("_").map(&:capitalize).join}#{"Controller" if asked}"
          path = asked ? "app/controllers/#{form}_controller.rb" : "app/services/#{form}.rb"
          File.write(File.join(root, path), "class #{name}#{" < ActionController::Base" if asked}\n  #{sides.fetch(side)}\nend\n")
        end
      end

      signatures = -> { Dir[File.join(root, "sig/sigfactory/**/*.rbs")].sort.to_h { [_1, File.read(_1)] } }
      place.(0)
      status, out, err = Shop.sigfactory(root, "untyped", "--since", "HEAD", "--json")
      assert_equal 1, status, err
      rows = out.lines.map { JSON.parse(_1) }
      APP.each_key do |form|
        found = rows.select { File.basename(_1["path"], ".rb").delete_suffix("_controller") == form.to_s }
        assert_equal [form.to_s[/\A(?:shared_name|[a-z]+)/]], found.map { _1["form"] }.uniq, "#{form}\n#{out}#{err}"
      end

      place.(1)
      # A quick run goes on from the last whole one, writes nothing, and
      # says the same of each form.
      held = signatures.()
      status, out, err = Shop.sigfactory(root, "untyped", "--since", "HEAD", "--quick")
      assert_equal [0, ""], [status, out], err
      refute_includes err, "no whole run"
      assert_equal held, signatures.()

      status, out, err = Shop.sigfactory(root, "untyped", "--since", "HEAD")
      assert_equal [0, ""], [status, out], err
      APP.each_key do |form|
        written = Dir[File.join(root, "sig/sigfactory/{#{form},#{form}_controller}.rbs")].map { File.read(_1) }.join
        results = written.scan(/^  (?:%a\{pure\} )?(?:private )?def (?:self\.)?(?:go|limit|call|total_with_postage|lonely|wait|phrase|number|note|pick|mark_by): \(.*\) \?\{ \(\?\) -> untyped \} -> (.+)$/).flatten
        refute_empty results, "#{form}: #{written}"
        assert_empty results.grep(/untyped/), written
      end

      # A comment is the author's word, and `assumed` says so of each.
      _, out, err = Shop.sigfactory(root, "assumed", "--json")
      said = out.lines.map { JSON.parse(_1) }.select { _1["assumed"] == Sigfactory::TypeComments::PREMISE }
      assert_equal ["{ \"name\" => String?, \"size\" => Integer? }", "String", "String?"], said.map { _1["type"] }.uniq.sort_by { [_1[0] == "{" ? 0 : 1, _1] }, err

      place.(0)
      held = signatures.()
      status, out, err = Shop.sigfactory(root, "untyped", "--since", "HEAD", "--quick", "--json")
      assert_equal 1, status, err
      named = ->(found) { found.map { _1.values_at("path", "line", "form") }.sort }
      assert_equal named.(rows), named.(out.lines.map { JSON.parse(_1) }), err
      assert_equal held, signatures.()
    end
  end

  # The name of a method is the author's to choose, so a shared one is said
  # and fails nothing. The app's own caller is no reason to rename, and a
  # class of a library may be the caller where it is the superclass.
  def test_a_shared_name_is_advice_alone
    place = lambda do |reason|
      Sigfactory::TypedForms::Place.new(kind: :parameter, owner: "::Desk", name: "build(order)", type: nil, reason: reason, before: nil, fresh: true)
    end
    ask = lambda do |reason, head|
      text = "#{head}\n  def build(order) = order\nend\n"
      Sigfactory::TypedForms.findings([place.(reason)], { "app/desk.rb" => text }, { "app/desk.rb" => Set[1, 2, 3], "app/views/desk.html.erb" => Set[3] }).first.map { [_1.form, _1.fails] }
    end
    library = "railties lib/rails.rb:3 may call a method named build on any object"
    assert_equal [[:shared_name, false]], ask.(library, "class Desk")
    assert_empty ask.(library, "class Desk < Thor::Group")
    assert_equal [[:shared_name, false]], ask.("the value passed at app/old.rb:3 is untyped", "class Desk")
    assert_empty ask.("the value passed at app/views/desk.html.erb:3 is untyped", "class Desk")
  end

  # What the change does not add, what it only moves, and what the author has
  # typed by hand is not held against it.
  def test_what_is_not_held_against_a_change
    project do |root|
      old = File.join(root, "lib/desk.rb")
      File.write(old, File.read(old).sub("text) = JSON", "text, _more = nil) = JSON"))
      assert_equal [0, ""], since(root), "a place that had no type before"

      File.write(old, "require \"json\"\nclass Desk\nend\n")
      File.write(File.join(root, "lib/desk/moved.rb"), "module Desk::Moved\n    def old(text) = JSON.parse(text)[\"old\"]\nend\n")
      assert_equal [0, ""], since(root), "a line that moved"

      write(root, :gap, "def pairs = JSON.parse(\"[]\").map { |row| String(row[\"name\"]) }")
      assert_equal [0, ""], since(root), "a cause with no other form"

      write(root, :own, "def title(text) = JSON.parse(text)[\"title\"]")
      assert_equal 1, since(root).first
      File.write(File.join(root, "sig/own.rbs"), "class Desk::Own\n  def title: (String text) -> untyped\nend\n")
      assert_equal [0, ""], since(root), "a method the author has typed"
    end
  end

  # One line can take the types of others away. Each form is asked alone,
  # since the first of them hides what the next one does.
  def test_a_line_that_takes_types_away_is_named_with_them
    {
      "def run(names, name) = names.map(&name)\n  def go = run([\"a\"], JSON.parse(\"{}\")[\"m\"])" => "write the call out in a block",
      "def self.make(name)\n    class_eval(\"def \#{name} = 1\")\n  end\n  make(ENV.fetch(\"NAME\"))" => "write the code out where it runs",
      "def initialize(row)\n    row.each { |name, value| instance_variable_set(\"@\#{name}\", value) }\n  end" => "write each variable out"
    }.each do |body, write|
      project("class Desk\n  def initialize = @name = \"desk\"\n  def name = @name\nend\n") do |root|
        write(root, :computed, body)
        status, out, err = Shop.sigfactory(root, "untyped", "--since", "HEAD")
        assert_equal 1, status, "#{body}\n#{out}#{err}"
        assert_includes out, write
        assert_match(/takes the type from: .*Desk/, out)
      end
    end
  end

  def test_what_it_cannot_ask
    project do |root|
      status, _, err = Shop.sigfactory(root, "untyped", "--since", "no-such-ref")
      assert_equal 2, status
      assert_match(/no commit that no-such-ref and HEAD share/, err)
      assert_equal 2, Shop.sigfactory(root, "untyped", "--since", "HEAD", "--all").first
      git(root, "rm", "-rq", "--cached", "sig")
      git(root, "-c", "user.name=Shop", "-c", "user.email=shop@example.com", "-c", "commit.gpgsign=false", "commit", "-q", "-m", "no signatures")
      status, _, err = Shop.sigfactory(root, "untyped", "--since", "HEAD")
      assert_equal 2, status
      assert_match(%r{holds no sig/sigfactory/}, err)
      File.write(File.join(root, "config/sigfactory.rb"), "")
      git(root, "reset", "-q", "HEAD~1")
      status, _, err = Shop.sigfactory(root, "untyped", "--since", "HEAD")
      assert_equal 2, status
      assert_match(/infer_types = true/, err)
    end
  end

  # The hunks of a diff say how many lines are theirs, so a line of code that
  # looks like a header is one of code.
  def test_the_lines_of_a_diff
    diff = "diff --git a/x.rb b/x.rb\n--- a/x.rb\n+++ b/x.rb\n@@ -1,2 +1 @@\n--- gone\n-  two\n+++ y\n@@ -9,0 +9,2 @@ def a\n+one\n+@@ -1 +1 @@\ndiff --git a/z.rb b/z.rb\ndeleted file mode 100644\n--- a/z.rb\n+++ /dev/null\n@@ -1 +0,0 @@\n-last\n"
    assert_equal [{ "x.rb" => Set[1, 9, 10] }, Set["-- gone", "two", "last"]], Sigfactory::Change.lines(diff)
  end

  private

  def since(root) = Shop.sigfactory(root, "untyped", "--since", "HEAD").first(2)

  # A gem of one class whose types are committed.
  def project(text = "require \"json\"\nclass Desk\n  def old(text) = JSON.parse(text)[\"old\"]\nend\n")
    Dir.mktmpdir do |root|
      File.write(File.join(root, "desk.gemspec"), "Gem::Specification.new { |s| s.name = \"desk\"; s.version = \"1\" }\n")
      FileUtils.mkdir_p([File.join(root, "lib/desk"), File.join(root, "config")])
      File.write(File.join(root, "lib/desk.rb"), text)
      Shop.sigfactory(root, "init")
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
      status, _, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, err
      commit(root)
      yield root
    end
  end

  def write(root, form, body)
    named = form.to_s.split("_").map(&:capitalize).join
    File.write(File.join(root, "lib/desk/#{form}.rb"), "class Desk::#{named}\n  #{body}\nend\n")
  end

  def commit(root)
    git(root, "init", "-q")
    git(root, "add", "-A")
    git(root, "-c", "user.name=Shop", "-c", "user.email=shop@example.com", "-c", "commit.gpgsign=false", "commit", "-q", "-m", "base")
  end

  def git(root, *command)
    out, status = Open3.capture2e("git", "-C", root, *command)
    assert status.success?, out
  end
end
