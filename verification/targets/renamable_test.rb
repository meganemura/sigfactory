# frozen_string_literal: true

# Exercise the shop's rename report without invoking tydy.
require "minitest/autorun"
require "hegel"
require "prism"
require "tmpdir"
require "fileutils"
require_relative "renamable"

class RenamableTest < Minitest::Test
  include Hegel::Syntax::Methods

  def test_refs_does_not_inherit_the_parent_lockfile
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p("#{dir}/refs")
      File.write("#{dir}/bundle", <<~'SH')
        #!/bin/sh
        printf '%s\n' "$BUNDLE_GEMFILE" "${BUNDLE_LOCKFILE-unset}" > "$BUNDLE_GEMFILE.env"
        echo '{"method":"Box#get","exit":0,"lines":[]}'
      SH
      File.chmod(0o755, "#{dir}/bundle")
      path = ENV.fetch("PATH")
      lock = ENV["BUNDLE_LOCKFILE"]
      begin
        ENV["PATH"] = "#{dir}#{File::PATH_SEPARATOR}#{path}"
        ENV["BUNDLE_LOCKFILE"] = "#{dir}/parent.lock"
        method = Renamable::Method.new("Box#get", "box.rb", 1)
        Renamable.ask([[method, 0]], dir, root: dir, calls: "#{dir}/calls.json", tydy: dir)
        assert_equal ["#{dir}/Gemfile", "unset"], File.readlines("#{dir}/Gemfile.env", chomp: true)
        assert_equal "#{dir}/parent.lock", ENV["BUNDLE_LOCKFILE"]
      ensure
        ENV["PATH"] = path
        ENV["BUNDLE_LOCKFILE"] = lock
      end
    end
  end

  def test_only_a_completed_check_leaves_calls_for_a_retry
    path = ENV.fetch("PATH")
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p("#{dir}/checked")
      output = "#{dir}/results"
      ENV["PATH"] = "#{dir}#{File::PATH_SEPARATOR}#{path}"
      File.write("#{dir}/scarp", <<~'SH')
        #!/bin/sh
        for arg do
          case "$arg" in --output=*) file=${arg#--output=} ;; esac
        done
        if test -f empty; then
          : > "$file"
          exit 0
        fi
        if test -f retry; then
          echo '{"files":[]}' > "$file"
          exit 1
        fi
        echo '{"files":' > "$file"
        echo 'write failed' >&2
        exit 2
      SH
      File.chmod(0o755, "#{dir}/scarp")
      _, err = capture_io { assert_raises(SystemExit) { Renamable.run(dir, output, tydy: dir) } }
      assert_includes err, "write failed"
      refute File.exist?("#{output}/calls.json")
      refute File.exist?("#{output}/scarp_flags.json")

      FileUtils.touch("#{dir}/checked/empty")
      capture_io { assert_raises(SystemExit) { Renamable.run(dir, output, tydy: dir) } }
      refute File.exist?("#{output}/calls.json")
      File.rename("#{dir}/checked/empty", "#{dir}/checked/retry")
      Renamable.run(dir, output, tydy: dir)
      assert_equal [], JSON.parse(File.read("#{output}/calls.json")).fetch("files")
      assert_includes JSON.parse(File.read("#{output}/scarp_flags.json")), "--exact-joins"
    end
  ensure
    ENV["PATH"] = path
  end

  def test_answers_without_their_calls_cannot_be_reused
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p("#{dir}/checked")
      output = "#{dir}/results"
      FileUtils.mkdir_p("#{output}/refs")
      saved = Renamable.refs_file(output, 0)
      File.write(saved, "kept")
      _, err = capture_io { assert_raises(SystemExit) { Renamable.run(dir, output, tydy: dir) } }
      assert_includes err, "fresh output folder"
      assert_equal "kept", File.read(saved)

      FileUtils.mkdir_p("#{output}/workers/0")
      File.rename("#{output}/refs", "#{output}/workers/0/refs")
      _, err = capture_io { assert_raises(SystemExit) { Renamable.run(dir, output, tydy: dir) } }
      assert_includes err, "fresh output folder"
    end
  end

  def test_rename_collects_calls_with_all_flags_and_no_saved_answers
    previous = ENV["SIGFACTORY_SCARP_FLAGS"]
    ENV["SIGFACTORY_SCARP_FLAGS"] = "all"
    Dir.mktmpdir do |dir|
      root = File.join(dir, "checked")
      output = File.join(dir, "results")
      FileUtils.mkdir_p(File.join(root, "examples"))
      File.write(File.join(root, "Steepfile"), "target :app do\n  check 'examples'\nend\n")
      File.write(File.join(root, "examples/greeting.rb"), %("hello".upcase\n))
      Renamable.run(dir, output, tydy: dir)
      calls = JSON.parse(File.read(File.join(output, "calls.json"))).fetch("files").first.fetch("calls")
      assert_equal ["upcase"], calls.map { _1.fetch("method_name") }
      assert_equal Sigfactory::ScarpProject.extensions - ["--untyped-answers"], ScarpFlags.for_calls
      flags = ["--exact-joins", *ScarpFlags.for_calls]
      ENV.delete("SIGFACTORY_SCARP_FLAGS")
      Renamable.run(dir, output, tydy: dir)
      capture_io { Renamable.summary(dir, output, top: 1) }
      assert_equal flags, JSON.parse(File.read(File.join(output, "summary.json"))).fetch("scarp_flags")

      # Calls from before the switches were recorded have no such file.
      File.delete(File.join(output, "scarp_flags.json"))
      Renamable.run(dir, output, tydy: dir)
      capture_io { Renamable.summary(dir, output, top: 1) }
      refute JSON.parse(File.read(File.join(output, "summary.json"))).key?("scarp_flags")
    end
  ensure
    ENV["SIGFACTORY_SCARP_FLAGS"] = previous
  end

  def test_calls_keep_an_unknown_receiver_on_either_branch
    Dir.mktmpdir do |dir|
      root = File.join(dir, "checked")
      output = File.join(dir, "results")
      # Keep the example outside app and lib so no method needs a tydy process.
      FileUtils.mkdir_p(["examples", "sig"].map { File.join(root, _1) })
      File.write(File.join(root, "Steepfile"), "target :app do\n  check 'examples'\n  signature 'sig'\nend\n")
      File.write(File.join(root, "examples/desk.rb"), <<~RUBY)
        class Desk
          def go(flag, any, left)
            (flag ? left : any).stamp
            (flag ? any : left).stamp
            (flag ? left : left).stamp
            left.stamp
          end
        end
      RUBY
      File.write(File.join(root, "sig/desk.rbs"), <<~RBS)
        class Left
          def stamp: () -> Integer
        end
        class Desk
          def go: (bool, untyped, Left) -> untyped
        end
      RBS
      Renamable.run(dir, output, tydy: dir)
      calls = JSON.parse(File.read(File.join(output, "calls.json"))).fetch("files").first.fetch("calls")
      stamps = calls.select { _1["method_name"] == "stamp" }.sort_by { _1.dig("start", "line") }
      assert_equal %w[untyped untyped ::Left ::Left], stamps.map { _1.fetch("receiver_type") }
    end
  end

  def test_the_first_free_refusals_partition_the_completed_answers
    view = { "reason" => "a template names price", "path" => "app/views/price.html.erb" }
    call = { "reason" => "the receiver is untyped", "path" => "app/models/order.rb" }
    other = call.merge("line" => 3, "fix" => "type item")
    fixed = { "reason" => "the gem shop looks up price by name" }
    causes = { view => "template", call => "instance variable @item", other => "library method ::Shop#item returns untyped" }
    answer = ->(rows, name) { Renamable::Answer.new(name, false, rows, [], causes) }
    Hegel.test(test_cases: 40, seed: 11) do |tc|
      size = tc.draw(integers(min_value: 1, max_value: 12))
      failed = tc.draw(integers(min_value: 0, max_value: 2))
      refused = [answer.call([view], "view"), answer.call([call, fixed], "fixed"), answer.call([other, call], "price")]
      refused.concat(Array.new(size) { |i| answer.call([view, call, other], "item#{i}") })
      allowed = [Renamable::Answer.new("::Order#total", true, [], [], {})]
      counts = Refusals.count(refused, allowed).merge("asked" => refused.size + 1 + failed, "tydy_failed" => failed, "renamable_on_gems" => 0)
      report = Renamable.free_refusals(refused, counts)
      assert_equal failed, report["tydy_failed"]
      places = report.fetch("places")
      assert_equal size + 2, places.size
      refute places.key?("fixed")
      assert_equal [[other["path"], 3, other["reason"], causes[other], "type item"],
                    [call["path"], nil, call["reason"], causes[call], nil]], places.fetch("price")
      assert_equal [causes[view], causes[call], causes[other]], places.fetch("item#{size - 1}").map { _1[3] }
      groups = report["groups"].to_h { [_1["cause"], _1["methods"]] }
      assert_equal({ "app/views" => 1, "instance variable" => size, causes[other] => 1 }, groups)
      report["groups"].each { assert_equal [_1["methods"], 3].min, _1["examples"].size }
      assert_raises(RuntimeError) { Renamable.free_refusals(refused, counts.merge("asked" => 0)) }
    end
  end

  def test_a_rename_that_stands_on_the_gems_is_in_no_share
    gems = { "reason" => "#{Renamable::ON_GEMS}no gem hands the app a controller, so the call reaches no method of ::Shop" }
    other = { "reason" => "the call goes through an interface" }
    run_time = { "reason" => "send #{Renamable::RUN_TIME}" }
    allowed = [[], [run_time], [other], [gems], [other, gems]].each_with_index.map { |rows, i| Renamable::Answer.new("::Shop#a#{i}", true, [], rows, {}) }
    row = { "reason" => "the receiver is untyped" }
    refused = Renamable::Answer.new("::Shop#b", false, [row], [], { row => "self" })
    counts = Renamable.count([*allowed, refused])

    assert_equal [6, 2, 1, 2, 1, 3], counts.values_at("asked", "renamable", "renamable_with_other_assumptions", "renamable_on_gems", "refused", "free_renamable")
    assert_equal [1, 1], counts.values_at("free_renamable_without_assumptions", "free_renamable_with_runtime_names")
    mixed = Renamable::Answer.new("::Shop#mixed", true, [], [other, run_time, run_time], {})
    conditional = Renamable::Answer.new("::Shop#conditional", true, [], [gems, run_time], {})
    assert_equal [0, 1], Renamable.count([mixed, conditional]).values_at("free_renamable_without_assumptions", "free_renamable_with_runtime_names")
    assert_equal 1, Renamable.free_refusals([refused], counts).fetch("groups").size
  end

  def defs(text)
    visitor = Renamable::Defs.new("app/models/parcel.rb")
    Prism.parse(text).value.accept(visitor)
    visitor.found.map(&:target)
  end

  # A receiver in parentheses lost its type where the call inside them did.
  def test_a_value_in_parentheses_is_traced_through_the_call_inside
    text = "def pages(count, size)\n  (count + size) / size\nend\n"
    point = ->(line, from, to) { { "start" => { "line" => line, "column" => from }, "end" => { "line" => line, "column" => to } } }
    context = { "class_name" => "::Pager", "method_name" => "pages" }
    inner = point[2, 3, 15].merge("method_name" => "+", "node" => "send", "kind" => "untyped",
                                  "receiver_chain" => [point[2, 3, 8].merge("node" => "lvar", "type" => "untyped", "context" => context)])
    outer = point[2, 2, 23].merge("method_name" => "/", "node" => "send", "kind" => "untyped",
                                  "receiver_chain" => [point[2, 2, 16].merge("node" => "begin", "type" => "untyped", "context" => context)])
    sends = [inner, outer].to_h { [CallGap.range(_1), _1] }
    place = CallGap::Place.new({}, sends, text)
    assert_equal "parameter count of ::Pager#pages", Renamable.lost_at(outer, place)

    alone = CallGap::Place.new({}, { CallGap.range(outer) => outer }, text)
    assert_equal "begin", Renamable.lost_at(outer, alone), "with no call inside, the node is all there is to say"
  end

  # tydy reads a compiled template in place of the template and a noted
  # text in place of its file, so their calls are where a root is traced.
  def test_the_compiled_texts_stand_at_the_files_they_replace
    Dir.mktmpdir do |run|
      folder = File.join(run, "compiled")
      FileUtils.mkdir_p(File.join(folder, "app/views/items"))
      FileUtils.mkdir_p(File.join(folder, "noted/app/models"))
      File.write(File.join(folder, "app/views/items/show.html.erb.rb"), "@item.price\n")
      File.write(File.join(folder, "noted/app/models/item.rb"), "price # @type self: ::Item\n")
      point = { "start" => { "line" => 1, "column" => 0 }, "end" => { "line" => 1, "column" => 11 } }
      manifest = { "version" => 1, "forwards" => [],
                   "templates" => [{ "path" => "app/views/items/show.html.erb", "handler" => "erb", "compiled" => "app/views/items/show.html.erb.rb" },
                                   { "path" => "app/views/items/raw.html.erb", "handler" => "erb", "reason" => "the handler gave no Ruby" }],
                   "noted" => [{ "path" => "app/models/item.rb", "text" => "noted/app/models/item.rb" }] }
      files = [{ "path" => "app/views/items/show.html.erb.rb", "calls" => [point.merge("method_name" => "price")] },
               { "path" => "noted/app/models/item.rb", "calls" => [] },
               { "path" => "app/models/order.rb", "calls" => [] }]
      File.write(File.join(folder, "templates.json"), JSON.generate(manifest))
      File.write(File.join(folder, "calls.json"), JSON.generate({ "version" => 1, "files" => files }))

      places = Renamable.compiled_places(run)
      assert_equal ["app/models/item.rb", "app/views/items/show.html.erb"], places.keys.sort
      template = places.fetch("app/views/items/show.html.erb")
      assert_equal "@item.price\n", template.text
      assert_equal ["price"], template.lost.values.map { _1["method_name"] }
      assert_equal({}, Renamable.compiled_places(Dir.mktmpdir), "a run with no compiled texts adds none")
    end
  end

  def test_each_def_gets_the_owner_rbs_gives_it
    text = <<~RUBY
      module Shipping
        class Parcel
          def weight = 1
          def self.heaviest = nil
          class << self
            def lightest = nil
          end
          included do
            def hidden = nil
          end
          class_methods do
            def bulk = nil
          end
        end
      end
      class Shipping::Crate
        def open = nil
      end
      def loose = nil
    RUBY
    assert_equal ["::Shipping::Parcel#weight", "::Shipping::Parcel.heaviest", "::Shipping::Parcel.lightest",
                  "::Shipping::Parcel::ClassMethods#bulk", "::Shipping::Crate#open"], defs(text)
  end

  def test_a_concern_block_names_the_same_methods_as_its_explicit_module
    Hegel.test(test_cases: 35, seed: 9) do |tc|
      count = tc.draw(integers(min_value: 1, max_value: 6))
      body = Array.new(count) { |i| "def label_#{i} = nil" }.join("\n")
      wrap = ->(opening) { "module Shop::Labels\n#{opening}\n#{body}\nend\ndef price = 1\nend" }
      assert_equal defs(wrap.call("module ClassMethods")), defs(wrap.call("class_methods do"))
    end
    assert_empty defs("module Shop; other.class_methods do; def hidden = nil; end; end")
    assert_empty defs("class_methods do; def hidden = nil; end")
  end

  def test_a_reason_without_its_names_groups_with_others
    assert_equal "the receiver is untyped, so the call may reach _",
                 Renamable.shape("the receiver is untyped, so the call may reach ::Parcel#weight")
    assert_equal %(a literal "_" spells the name), Renamable.shape(%(a literal "weight" spells the name))
    assert_equal "_(:_) names the method by a literal", Renamable.shape("respond_to?(:weight) names the method by a literal")
    assert_equal "the type checker could not resolve the call (_) on _",
                 Renamable.shape("the type checker could not resolve the call (no_method) on (::Parcel | nil)")
  end

  # Two workers' answers, each in its own folder, by the index of the
  # method: worker 0 has the even ones and worker 1 the odd ones.
  def worker_folders(dir, indexes)
    folders = ["#{dir}/workers/0", "#{dir}/workers/1"]
    indexes.each do |index|
      folder = folders[index % 2]
      FileUtils.mkdir_p("#{folder}/refs")
      File.write(Renamable.refs_file(folder, index), "answer #{index}\n")
    end
    folders
  end

  def test_a_retry_cannot_assign_a_saved_answer_to_another_method
    Dir.mktmpdir do |dir|
      root = "#{dir}/checked"
      output = "#{dir}/results"
      FileUtils.mkdir_p("#{root}/lib")
      FileUtils.mkdir_p("#{output}/refs")
      File.write("#{output}/calls.json", '{"files":[]}')
      source = "#{root}/lib/box.rb"
      File.write(source, "class Box\n  def get = 1\n  def put = 2\nend\n")
      methods = Renamable.defs(root)
      assert_equal 2, methods.size
      methods.each_with_index do |method, i|
        File.write(Renamable.refs_file(output, i), JSON.generate(method: method.to_h, exit: 0, err: "") + "\n")
      end
      Renamable.run(dir, "#{output}/", tydy: dir)
      original = File.read("#{output}/methods.json")

      ["  def get = 1\n  def put = 2\n  def extra = 3", "  def put = 2\n  def get = 1", "  def get = 1", "\n  def get = 1\n  def put = 2"].each do |body|
        File.write(source, "class Box\n#{body}\nend\n")
        _, err = capture_io { assert_raises(SystemExit) { Renamable.run(dir, output, tydy: dir) } }
        assert_includes err, "fresh output folder"
        assert_equal original, File.read("#{output}/methods.json")
      end
    end
  end

  def test_a_saved_index_needs_a_matching_header
    Dir.mktmpdir do |output|
      FileUtils.mkdir_p("#{output}/refs")
      methods = [Renamable::Method.new("Box#get", "box.rb", 1), Renamable::Method.new("Box#put", "box.rb", 2)]
      saved = Renamable.refs_file(output, 1)
      File.write(saved, JSON.generate(method: methods.last.to_h) + "\n")
      assert_equal Set[1], Renamable.saved_indexes(output, methods)
      [[], methods.reverse].each do |changed|
        capture_io { assert_raises(SystemExit) { Renamable.saved_indexes(output, changed) } }
      end
      ["", "{", "{}", "null"].each do |bad|
        File.write(saved, bad)
        capture_io { assert_raises(SystemExit) { Renamable.saved_indexes(output, methods) } }
      end
    end
  end

  def test_merge_puts_every_answer_in_refs_by_index
    Dir.mktmpdir do |dir|
      folders = worker_folders(dir, [0, 1, 2, 3, 4])
      Renamable.merge(folders, dir, [0, 1, 2, 3, 4])
      assert_equal (0..4).map { format("%05d.jsonl", _1) }, Dir.children("#{dir}/refs").sort
      assert_equal "answer 3\n", File.read("#{dir}/refs/00003.jsonl")
    end
  end

  def test_merge_fails_when_one_workers_output_is_gone
    Dir.mktmpdir do |dir|
      folders = worker_folders(dir, [0, 1, 2, 3, 4])
      FileUtils.rm_r("#{folders[1]}/refs")
      error = assert_raises(RuntimeError) { Renamable.merge(folders, dir, [0, 1, 2, 3, 4]) }
      assert_equal "no worker answered the index 1, 3", error.message
      refute File.exist?("#{dir}/refs")
    end
  end

  def test_merge_fails_on_an_index_answered_twice_or_not_asked
    Dir.mktmpdir do |dir|
      folders = worker_folders(dir, [0, 1, 2])
      File.write(Renamable.refs_file(folders[1], 2), "again\n")
      assert_equal "the index 2 was answered by two workers", assert_raises(RuntimeError) { Renamable.merge(folders, dir, [0, 1, 2]) }.message
      FileUtils.rm(Renamable.refs_file(folders[1], 2))
      assert_equal "a worker answered the index 2, which was not asked", assert_raises(RuntimeError) { Renamable.merge(folders, dir, [0, 1]) }.message
    end
  end
end
