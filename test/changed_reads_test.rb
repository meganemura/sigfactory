# frozen_string_literal: true

require "test_helper"
require "prism"
require "hegel"
require "sigfactory/changed_reads"

# ChangedReads names the reads that the checker took as not nil after a
# test of a pure reader, where a change of the record can come between,
# with no checker and no file. The calls here stand for what the checker
# reached: box is the pure reader, label changes nothing, and any other
# call reached nothing the signatures say is without effect.
class ChangedReadsTest < Minitest::Test
  include Hegel::Syntax::Methods

  PATH = "app/models/crate.rb"
  PURE = Set["::Crate::_Record#box"].freeze
  READ_ONLY = Set["::Crate::_Record#label"].freeze
  # A writer of a column that keys box changes box; one of another column
  # changes that column alone.
  WRITES = { "::Crate#box_id=" => Set["box_id", "box"], "::Crate#note=" => Set["note"] }.freeze

  # Each call of the text as the checker would answer it, with every
  # call on a read of box given a receiver without nil.
  def calls(text)
    found = []
    walk = lambda do |node|
      if node.is_a?(Prism::CallNode)
        reached = { box: ["::Crate::_Record#box"], label: ["::Crate::_Record#label"], "box_id=": ["::Crate#box_id="], "note=": ["::Crate#note="],
                    cache: ["::Crate#cache"], stamp: ["::Crate#stamp"], swap: ["::Crate#swap"], loop_back: ["::Crate#loop_back"], renew: ["::Crate#renew"],
                    empty: ["::Crate#empty"], pass_on: ["::Crate#pass_on"], weigh: ["::Crate#weigh"], renote: ["::Crate#renote"], rebox: ["::Crate#rebox"],
                    unread: ["::Crate#unread"], tilt: ["::Crate#tilt"], tip: ["::Crate#tip"], keep: ["::Crate#keep"], many: ["::Crate#many"], lid: ["::Crate#lid"], fill: ["::Crate#fill"], copy: ["::Crate#copy"], spent: ["::Crate#spent"],
                    raise: ["::Kernel#raise"], new: ["::Class#new"] }.fetch(node.name, [])
        narrowed = node.receiver.is_a?(Prism::CallNode) && node.receiver.name == :box
        found << Sigfactory::Parameters::Call.new(
          path: PATH, line: node.location.start_line, name: node.name.to_s, kind: "typed", receiver: nil,
          receiver_type: narrowed ? "::Box" : nil, reached: reached, arguments: [], keywords: {}, spread: nil
        )
      end
      node.compact_child_nodes.each { walk.(_1) }
    end
    walk.(Prism.parse(text).value)
    found
  end

  def reads(body)
    text = "class Crate\n  attr_reader :weight\n\n  def pack(crate)\n#{body.gsub(/^/, "    ")}  end\nend\n"
    Sigfactory::ChangedReads.of({ PATH => text }, calls(text), PURE, READ_ONLY, WRITES).map(&:message)
  end

  def test_only_a_write_to_the_tested_reader_breaks_a_predicate
    Hegel.test(test_cases: 48, seed: 17) do |tc|
      test = tc.draw(sampled_from(["if crate.box.present?", "unless crate.box.blank?", "if !crate.box.blank?",
                                   "if !crate.box.nil?", "unless crate.box.nil?", "if crate.box.nil?\nreturn\nelse"]))
      write = tc.draw(sampled_from(["crate.box_id = nil", "crate.note = nil", "other.box_id = nil"]))
      found = reads("#{test}\n#{write}\ncrate.box.open\nend\n")
      assert_equal(write == "crate.box_id = nil" ? 1 : 0, found.size)
    end
  end

  # A heredoc's text lies after the call that takes it, and is read before
  # that call runs.
  def test_a_read_in_a_heredoc_comes_before_the_call_that_takes_it
    assert_empty reads("return unless box\nself.box_id = pack_up <<~TEXT\n  \#{box.open}\nTEXT\n")
    assert_equal 1, reads("return unless box\nself.box_id = 1\npack_up <<~TEXT\n  \#{box.open}\nTEXT\n").size
  end

  def test_a_read_with_nothing_between_is_kept
    assert_empty reads("return unless box\nlabel\nweight\nbox.open\n")
    assert_empty reads("box && box.open\n")
  end

  def test_a_call_on_self_between_the_test_and_the_read_is_named
    assert_equal ["Crate#box can be nil here. It was checked on line 5, but the call seal on line 6 can change it."],
                 reads("return unless box\nseal\nbox.open\n")
    assert_equal ["Crate#box can be nil here. It was checked on line 5, but yield on line 6 can change it."],
                 reads("return unless box\nyield\nbox.open\n")
  end

  def test_a_new_value_of_the_variable_is_a_change
    assert_equal ["Crate#box can be nil here. It was checked on line 5, but the write crate = Crate.new on line 6 can change it."],
                 reads("return unless crate.box\ncrate = Crate.new\ncrate.box.open\n")
    assert_empty reads("return unless crate.box\nother = Crate.new\ncrate.box.open\n")
  end

  def test_a_change_later_in_the_same_loop_is_named
    assert_equal ["Crate#box can be nil here. It was checked on line 5, but the call box= on line 8 can change it."],
                 reads("return unless box\n[1].each do\n  box.open\n  self.box = nil\nend\n")
    assert_empty reads("[1].each do\n  next unless box\n  box.open\n  self.box = nil\nend\n")
  end

  def test_a_writer_changes_only_the_readers_it_writes
    assert_empty reads("return unless box\nself.note = \"x\"\nbox.open\n")
    assert_empty reads("return unless crate.box\ncrate.note = \"x\"\ncrate.box.open\n")
    assert_equal ["Crate#box can be nil here. It was checked on line 5, but the call box_id= on line 6 can change it."],
                 reads("return unless box\nself.box_id = nil\nbox.open\n")
    assert_equal ["Crate#box can be nil here. It was checked on line 5, but the call box_id= on line 6 can change it."],
                 reads("return unless crate.box\ncrate.box_id = nil\ncrate.box.open\n")
  end

  # Methods of the app that the read's def calls on self.
  HELPERS = <<~RUBY
    def cache
      @cache ||= label
    end

    def stamp
      self.note = "x"
      cache
    end

    def swap
      self.box_id = nil
    end

    def loop_back
      seal
    end

    def renew
      @crate = nil
    end
  RUBY

  # Methods that take a crate, after the def so that its lines stay.
  TAKERS = <<~RUBY
    def empty(other)
      other.box_id = nil
    end

    def pass_on(size, other)
      empty(other)
    end

    def weigh(other) = other.label

    def renote(other) = other.update!(note: 1)

    def rebox(other) = other.update!("box" => nil)

    def fill(other) = other.box ||= label

    def copy(other)
      other = other.dup
      other.box = nil
    end

    def spent(other)
      other.box = nil
      other = label
    end

    def unread(other) = other.scramble

    def tilt(other) = other.tip

    def keep(other) = @kept = other

    def many(*others) = others.each { _1.box = nil }

    def lid(other) = Lid.new(other)

    def tip
      self.box = nil
    end
  RUBY

  def reads_with_helpers(body, guessed: false)
    text = "class Crate\n#{HELPERS.gsub(/^(?=.)/, "  ")}\n  def pack(crate)\n#{body.gsub(/^/, "    ")}  end\n\n#{TAKERS.gsub(/^(?=.)/, "  ")}end\n"
    Sigfactory::ChangedReads.of({ PATH => text }, calls(text), PURE, READ_ONLY, WRITES, guessed:).map(&:message)
  end

  def test_a_method_of_the_app_changes_what_its_body_can_change
    assert_empty reads_with_helpers("return unless box\ncache\nbox.open\n")
    assert_empty reads_with_helpers("return unless box\nstamp\nbox.open\n")
    assert_empty reads_with_helpers("return unless crate.box\ncrate.stamp\ncrate.box.open\n")
    assert_equal ["Crate#box can be nil here. It was checked on line 24, but the call swap on line 25 can change it."],
                 reads_with_helpers("return unless box\nswap\nbox.open\n")
    # seal reached nothing the app or the signatures say: a finding needs a
    # reason, and only a caller that asks whether a refusal may go hears of it.
    assert_empty reads_with_helpers("return unless box\nloop_back\nbox.open\n")
    assert_equal ["Crate#box can be nil here. It was checked on line 24, but the call loop_back on line 25 can change it."],
                 reads_with_helpers("return unless box\nloop_back\nbox.open\n", guessed: true)
  end

  # A row that is saved runs the callbacks, which may write any attribute, and
  # a method that hands the record on may change none.
  def saved(callbacks, body)
    text = "class Crate\n  #{callbacks}\n  def pack(attributes)\n#{body.gsub(/^/, "    ")}  end\n\n  def clear = self.box = nil\n  def mark = self.note = nil\n  " \
           "def cache = Mailer.with(crate: self).deliver_later\n  def stamp = update!(note: nil)\n  def swap = update!(box: nil)\n  def renew = reload\n  def empty = item.update!(box: nil)\nend\n"
    Sigfactory::ChangedReads.of({ PATH => text }, calls(text), PURE, READ_ONLY, WRITES).map { _1.message[/but (.*) on line \d+ can change it/, 1] }
  end

  def test_a_save_changes_what_it_names_and_what_the_callbacks_write
    between = ->(callbacks, line) { saved(callbacks, "return unless box\n#{line}\nbox.open\n") }
    ["save!", "update!(note: 1)", "update!(note: nil, box: 1)", "touch", "update_columns(note: nil)", "cache", "stamp", "empty"].each do |line|
      assert_empty between.("before_save :mark, if: :ready?", line), line
    end
    ["valid?", "invalid?", "validate", "validate!"].each do |line|
      assert_empty between.("after_save :clear", line), line
      ["before_validation :clear", "validate :clear", "after_validation { clear }", "normalizes :box, with: ->(s) { s }",
       "before_save :clear\nvalidate { save! }"].each do |callbacks|
        assert_equal ["the call #{line}"], between.(callbacks, line), "#{callbacks} #{line}"
      end
    end
    ["save!", "update!(note: 1)", "touch"].each do |line|
      ["before_save :clear", "validate :clear", "after_commit { clear }", "before_save -> { self.box = nil }", "before_validation { |crate| crate.box_id = nil; crate.box = nil }", "normalizes :box, with: ->(text) { text }"].each do |callbacks|
        assert_equal ["the call #{line[/\A\w+!?/]}"], between.(callbacks, line), "#{callbacks} #{line}"
      end
    end
    ["update!(box: nil)", "update!(attributes)", "assign_attributes(\"box\" => nil)", "update!(note: 1, **attributes)", "reload", "swap", "renew", "clear", "scramble"].each do |line|
      assert_equal ["the call #{line[/\A\w+!?/]}"], between.("before_save :mark", line), line
    end
  end

  # The change a line of the def makes, in the words of the message.
  def change(body, guessed: false) = reads_with_helpers(body, guessed:).map { _1[/but (.*) can change it/, 1] }

  def test_a_write_with_no_call_written_is_a_change
    ["self.box, self.note = nil, 1", "self.box_id, self.note = nil, 1", "self.box &&= nil", "for self.box in [nil] do end", "self.box_id += 1"].each do |line|
      assert_equal 1, change("return unless box\n#{line}\nbox.open\n").size, line
    end
    ["self.note, self.note = 1, 2", "self.note += 1", "self.box ||= label"].each { assert_empty change("return unless box\n#{_1}\nbox.open\n"), _1 }
  end

  def test_a_block_kept_in_a_local_changes_what_its_body_changes_where_the_local_is_read
    ["-> { self.box_id = nil }", "proc { self.box_id = nil }", "lambda { swap }"].each do |block|
      assert_equal ["the block in drop on line 26"], change("drop = #{block}\nreturn unless box\ndrop.call\nbox.open\n"), block
      assert_empty change("drop = #{block}\ndrop.call\nreturn unless box\nbox.open\n"), block
    end
    assert_empty change("drop = -> { self.note = 1 }\nreturn unless box\ndrop.call\nbox.open\n")
  end

  def test_a_record_passed_to_a_method_of_the_app_is_changed_by_what_it_calls_on_the_parameter
    assert_equal ["the call empty on line 25"], change("return unless crate.box\nempty(crate)\ncrate.box.open\n")
    assert_equal ["the call empty on line 25"], change("return unless box\nempty(self)\nbox.open\n")
    assert_equal ["the call pass_on on line 25"], change("return unless box\npass_on(1, self)\nbox.open\n")
    assert_empty change("return unless crate.box\nweigh(crate)\ncrate.box.open\n")
    assert_empty change("return unless crate.box\npass_on(crate, 1)\ncrate.box.open\n")
    assert_equal ["the call rebox on line 25"], change("return unless box\nrebox(self)\nbox.open\n")
    assert_equal ["the call tilt on line 25"], change("return unless box\ntilt(self)\nbox.open\n")
    # What fills the reader, or writes a copy, leaves it as the test found it.
    assert_empty change("return unless box\nfill(self)\nbox.open\n")
    assert_empty change("return unless box\ncopy(self)\nbox.open\n")
    assert_equal ["the call spent on line 25"], change("return unless box\nspent(self)\nbox.open\n")
    assert_empty change("return unless box\nrenote(self)\nbox.open\n")
  end

  # The checker holds such a read sound, so a finding needs a write that was
  # read; a refusal the checker gave stays where one may be.
  def test_a_call_on_the_parameter_that_cannot_be_read_counts_only_where_guessed
    body = "return unless box\nunread(self)\nbox.open\n"
    assert_empty change(body)
    assert_equal ["the call unread on line 25"], change(body, guessed: true)
    # A record that is kept, and code that the text does not give.
    ["keep(self)", "weigh(size: self)", "weigh(*[self])", "Lid.new(self)", "many(self)", "lid(self)", "me = self", "@drop.call", "label.take(self)"].each do |line|
      assert_empty change("return unless box\n#{line}\nbox.open\n"), line
      assert_equal 1, change("return unless box\n#{line}\nbox.open\n", guessed: true).size, line
    end
    ["weigh(self)", "return if self == label"].each { assert_empty change("return unless box\n#{_1}\nbox.open\n", guessed: true), _1 }
    list = "return unless box\nself.unknown, self.note = 1, 2\nbox.open\n"
    assert_empty change(list)
    assert_equal 1, change(list, guessed: true).size
  end

  # A modifier's test stands after the code it guards, and runs before it.
  def test_a_modifiers_test_runs_first
    assert_equal ["the call swap on line 24"], change("(swap; box.open) if box\n")
    assert_empty change("box.open if box\n")
    assert_empty change("swap if box.nil?\nbox || label\n")
  end

  def test_a_change_in_the_other_branch_does_not_reach_the_read
    assert_empty change("if box && label\n  swap\nelse\n  box.open\nend\n")
    assert_equal ["the call swap on line 27"], change("return unless box\nwhile label\n  if label\n    swap\n  else\n    box.open\n  end\nend\n")
  end

  def test_a_method_of_the_app_that_writes_an_instance_variable_changes_it
    assert_empty reads_with_helpers("return unless @crate.box\ncache\n@crate.box.open\n")
    assert_equal ["Crate#box can be nil here. It was checked on line 24, but the call renew on line 25 can change it."],
                 reads_with_helpers("return unless @crate.box\nrenew\n@crate.box.open\n")
  end

  # A test in one arm says nothing of a change in the other, and an arm that
  # returns after its change does not reach the read.
  def test_each_way_to_the_read_is_followed_on_its_own
    ["return unless box\nif label\n  seal\nelse\n  return unless box\nend\nbox.open\n", "return unless box\nunless label\n  return unless box\nelse\n  seal\nend\nbox.open\n",
     "return unless box\nseal\nitems.each { return unless box }\nbox.open\n", "return unless box\nif label\n  seal\n  return if note\nend\nbox.open\n",
     "return unless box\nwhile label\n  seal\n  break if note\n  return\nend\nbox.open\n", "return unless box\nif label\n  seal\n  pack = -> { return }\nend\nbox.open\n",
     "begin\n  return unless box\n  if label\n    seal\n    raise note\n  end\nrescue\n  box.open\nend\n"].each { assert_equal 1, reads(_1).size, _1 }
    ["return unless box\nif label\n  seal\n  return\nend\nbox.open\n", "return unless box\nif label\n  seal\n  raise note\nend\nbox.open\n",
     "return unless box\nif label\n  seal\n  return unless box\nend\nbox.open\n", "return unless box\nseal if label\nreturn unless box\nbox.open\n",
     "return unless box\nseal\nreturn if box.nil?\nbox.open\n", "return unless box\nseal\nbox || label\n", "return unless box\nseal\nbox.open if label && box\n", "return unless box\nseal\nif label\n  return unless box\n  box.open\nend\n"].each { assert_empty reads(_1), _1 }
  end

  # A method of that name may return, so an arm that ends with it goes on.
  def test_a_raise_of_the_projects_own_does_not_leave
    body = "return unless box\nif label\n  seal\n  raise note\nend\nbox.open\n"
    text = "class Crate\n  def pack\n#{body.gsub(/^/, "    ")}  end\nend\n"
    found = ->(other, reached = nil) do
      seen = calls(text).map { |call| reached && call.name == "raise" ? call.with(reached:) : call }
      Sigfactory::ChangedReads.of({ PATH => text, "app/models/other.rb" => other }, seen, PURE, READ_ONLY, WRITES).size
    end
    assert_equal 0, found.("class Other\n  def go = raise(\"raise it\")\nend\n")
    ["class Small < Crate\n  def raise(*) = nil\nend\n", "Crate.define_method(:raise) { |*| nil }\n", "class Crate\n  alias raise label\nend\n"].each { assert_equal 1, found.(_1), _1 }
    [["::Crate#raise"], []].each { assert_equal 1, found.("", _1), _1.inspect }
  end

  # `other = crate` is one record under two names.
  def test_a_change_through_another_name_of_the_record_is_named
    ["other = crate\nreturn unless crate.box\nother.box_id = nil\ncrate.box.open\n", "other = crate\nreturn unless other.box\ncrate.reload\nother.box.open\n",
     "other = self\nreturn unless box\nother.seal\nbox.open\n", "one = crate\nother = one\nreturn unless crate.box\nother.box_id = nil\ncrate.box.open\n"].each do |body|
      assert_equal 1, reads(body).size, body
    end
    ["other = crate\nreturn unless crate.box\nother.note = nil\ncrate.box.open\n", "other = crate.copy\nreturn unless crate.box\nother.reload\ncrate.box.open\n",
     "other = crate\nother = label\nreturn unless crate.box\nother.reload\ncrate.box.open\n",
     "other = crate\nreturn unless crate.box\nother = label\ncrate.box.open\n"].each { assert_empty reads(_1), _1 }
  end

  # A writer of an association sets the column that keys it.
  def test_a_record_handed_to_a_writer_of_an_association_loses_its_key
    text = "class Crate\n  def swap(other) = other.box = label\n\n  def pack\n    return unless box_id\n    swap(self)\n    box_id\n  end\nend\n"
    found = calls(text).map { _1.name == "box_id" ? _1.with(reached: ["::Crate::_Record#box_id"]) : _1 }
    named = ->(keys) { Sigfactory::ChangedReads.of({ PATH => text }, found, Set["::Crate::_Record#box_id"], READ_ONLY, WRITES, keys:).size }
    assert_equal [0, 1], [named.({}), named.({ "box" => Set["box_id"] })]
  end

  def test_a_read_the_checker_did_not_narrow_is_left_to_the_checker
    assert_empty reads("return unless box\nseal\nbox&.open\n")
    assert_empty reads("seal\nbox.open\n")
  end
end
