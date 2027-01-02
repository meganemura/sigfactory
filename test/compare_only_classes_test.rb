# frozen_string_literal: true

require "test_helper"
require "sigfactory/names/compare_only_classes"
require "sigfactory/names/handed_classes"

class CompareOnlyClassesTest < Minitest::Test
  def entries(text) = Sigfactory::CompareOnlyClasses.entries({ "library.rb" => text })

  def test_recognizes_hash_and_array_rescue_tables
    hash_lib = <<~RUBY
      class Desk
        def self.rescue_with(error, name) = answers[error] = name
        def self.answers = @answers ||= {}
        def run(job)
          public_send(job)
        rescue *self.class.answers.keys => error
          send(self.class.answers.fetch(error.class), error)
        end
        def refuse(error) = raise(error, "not today")
      end
    RUBY
    array_lib = <<~RUBY
      class Desk
        class << self
          def rescue_with(error, name)
            answers << [error, name]
          end
          def answers
            @answers ||= []
          end
        end
        def run(job)
          public_send(job)
        rescue StandardError => error
          _, name = self.class.answers.find { |kind, _| kind === error }
          name ? send(name, error) : raise
        end
        def refuse(error)
          raise error.new("not today")
        end
      end
    RUBY
    assert_equal [Sigfactory::CompareOnlyClasses::Entry.new(owner: "Desk", name: "rescue_with", index: 0, reader: "answers")], entries(hash_lib)
    assert_equal [Sigfactory::CompareOnlyClasses::Entry.new(owner: "Desk", name: "rescue_with", index: 0, reader: "answers")], entries(array_lib)
  end

  def test_rejects_unsafe_libraries_and_container_leaks
    unsafe = [
      # send bypassing forbidden checks in singleton method
      "class Desk\n  def self.answers = @answers ||= {}\n  def self.rescue_with(k, h) = answers[k] = h\n  def self.dispatch = send(:answers).each_key { |k| k.new('x') }\nend",
      # send with symbol naming reader in instance method
      "class Desk\n  def self.answers = @answers ||= {}\n  def self.rescue_with(k, h) = answers[k] = h\n  def run = self.class.send(:answers)\nend",
      # container leaked from another class in the library
      "class Desk\n  def self.answers = @answers ||= {}\n  def self.rescue_with(k, h) = answers[k] = h\nend\nclass Runner\n  def self.boom = Desk.answers.each_key { |k| k.new('x') }\nend",
      # underscore local variable read
      "class Desk\n  def self.answers = @answers ||= []\n  def self.rescue_with(k, h) = answers << [k, h]\n  def self.dispatch(err)\n    _, h = answers.find { |k, _| k === err }\n    _.new('x') if _\n  end\nend",
      # MultiWriteNode return value not discarded
      "class Desk\n  def self.answers = @answers ||= []\n  def self.rescue_with(k, h) = answers << [k, h]\n  def self.dispatch(err)\n    return nil unless err\n    k, h = answers.find { |x, _| x === err }\n  ensure\n    k === err\n  end\nend",
      # AliasMethodNode inside singleton method
      "class Desk\n  def self.answers = @answers ||= {}\n  def self.rescue_with(k, h) = answers[k] = h\n  class << self\n    def sneaky\n      alias leak answers\n    end\n  end\nend",
      # Core reopening via singleton class or KeyError
      "class Desk\n  def self.rescue_with(k, h) = k === h\nend\nclass << Hash\n  def keys = []\nend",
      "class Desk\n  def self.rescue_with(k, h) = k === h\nend\nclass KeyError; end",
      # Subclass in library calling reader
      "class Desk\n  def self.answers = @answers ||= {}\n  def self.rescue_with(k, h) = answers[k] = h\nend\nclass Sub < Desk\n  def self.leak = answers\nend",
      # raise/new inside method
      "class Desk\n  def self.refuse(k) = raise(k, 'x')\nend"
    ]
    unsafe.each { |text| assert_empty entries(text), text }

    # `other === klass` rejects `klass` (index 0) because `other.===` receives it.
    rhs = "class Desk\n  def self.check(klass, other) = other === klass\nend"
    assert_empty entries(rhs).select { _1.index == 0 }
  end

  def test_handed_classes_blocks_aliases_reflection_and_wrong_receivers
    desk = [Sigfactory::CompareOnlyClasses::Entry.new(owner: "Desk", name: "rescue_with", index: 0, reader: "answers")]
    [
      "module Foo; end\nFoo::Alias = Refused\nraise Foo::Alias, 'x'",
      "Refused.ancestors.first.new('x')",
      "Refused.singleton_method(:new).call('x')",
      "Refused.try(:new, 'x')",
      "Refused.send(:new, 'x')",
      "Refused.exception('x')",
      "raise Refused, 'x'",
      "fail Refused, 'x'"
    ].each do |text|
      found = Sigfactory::HandedClasses.new({ "a.rb" => text }, compare_only: desk, superclasses: { "Till" => ["Desk"] }).found
      assert_equal "a.rb:1", found["Refused"], text if text.start_with?("Refused") || text.start_with?("raise") || text.start_with?("fail")
      assert found.key?("Refused"), text
    end

    # Local alias of Desk, reflection on Desk, nested shadowing, and calling reader disable compare_only.
    [
      "d = Desk\nd.send(:answers)\nclass Till < Desk\n  rescue_with Refused, :h\nend",
      "Desk.method(:answers)\nclass Till < Desk\n  rescue_with Refused, :h\nend",
      "class << Desk\n  def leak = 1\nend\nclass Till < Desk\n  rescue_with Refused, :h\nend",
      "module App\n  class Desk\n    def self.rescue_with(k, h) = k.new('x')\n  end\n  class Till < Desk\n    rescue_with Refused, :h\n  end\nend",
      "class Till < Desk\n  rescue_with Refused, :answers\nend"
    ].each do |text|
      found = Sigfactory::HandedClasses.new({ "a.rb" => text }, compare_only: desk, superclasses: { "Till" => ["Desk"] }).found
      assert found.key?("Refused"), text
    end

    # Valid rescue_from only allowed on listed owners, never in keyword with:
    ok_rf = Sigfactory::HandedClasses.new(
      { "a.rb" => "class MyCtrl < ActionController::Base\n  rescue_from Refused, with: :handle\nend" },
      rescue_from_owners: Set["MyCtrl"]
    ).found
    assert_empty ok_rf

    bad_rf_owner = Sigfactory::HandedClasses.new(
      { "a.rb" => "class Plain\n  rescue_from Refused, with: :handle\nend" },
      rescue_from_owners: Set["MyCtrl"]
    ).found
    assert bad_rf_owner.key?("Refused")

    bad_rf_kw = Sigfactory::HandedClasses.new(
      { "a.rb" => "class MyCtrl < ActionController::Base\n  rescue_from Refused, with: Refused\nend" },
      rescue_from_owners: Set["MyCtrl"]
    ).found
    assert bad_rf_kw.key?("Refused")
  end
end
