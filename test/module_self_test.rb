# frozen_string_literal: true

# ModuleSelf: what self is in the defs of a module that several classes hold
# or that a class extends itself with. The pure part, and what `sigfactory
# check` says of such modules in the booted shop.

require "test_helper"
require "sigfactory/checker/implements"
require "sigfactory/refusals/module_self"

class ModuleSelfTest < Minitest::Test
  def test_a_module_is_found_by_the_name_its_nesting_gives_it
    text = <<~RUBY
      module Shop
        module Marked
          def mark = 1
        end
        module ::Marked
        end
        module Other; end
      end
    RUBY
    assert_equal({ 2 => "A" }, Sigfactory::ModuleSelf.notes(text, { "Shop::Marked" => "A", "Shop::Other" => "B" }))
    assert_equal({ 5 => "C" }, Sigfactory::ModuleSelf.notes(text, { "Marked" => "C" }))
    assert_equal "  module Marked # @type instance: A\n", Sigfactory::Implements.instances(text, { 2 => "A" }).lines[1]
  end

  # `def newest = x` has no line inside it for a note, so the text the checker
  # reads has it with `end`, each name where it was.
  def test_a_def_with_no_end_in_class_methods_takes_its_note
    text = <<~RUBY
      module Stamped
        class_methods do
          def newest = order(:id).last

          def first_of(count) = order(:id)
            .first(count)
          private def oldest = order(:id).first
          def spelled = <<~TEXT
            a
          TEXT
          def last_def = newest
        end
      end
    RUBY
    written = Sigfactory::Implements.annotate(text, ->(_) { true }, ->(_) { "singleton(::Order)" })
    assert_equal <<~RUBY, written
      module Stamped
        class_methods do # @implements ::Stamped::ClassMethods
          def newest ; order(:id).last # @type self: singleton(::Order)
      end
          def first_of(count) = order(:id)
            .first(count)
          private def oldest ; order(:id).first # @type self: singleton(::Order)
      end;def spelled = <<~TEXT
            a
          TEXT
          def last_def ; newest # @type self: singleton(::Order)
      end;end
      end
    RUBY
    assert Prism.parse(written).success?
  end

  # In each file, the last call is one that raises on the class that runs it,
  # or on one of those that do.
  FILES = {
    "app/models/concerns/found_by_note.rb" => <<~RUBY,
      module FoundByNote
        def noted(note) = where(note: note).order(:id)
        def misspelled(note) = wher(note: note)
      end
    RUBY
    "app/models/concerns/stamped.rb" => <<~RUBY,
      module Stamped
        extend ActiveSupport::Concern
        class_methods do
          def newest = order(id: :desc).first
          def misspelled = ordr(id: :desc).first
        end
      end
    RUBY
    "app/models/concerns/kept_note.rb" => <<~RUBY,
      module KeptNote
        def kept = own_note
        def misspelled = own_noot
      end
    RUBY
    "app/services/trail.rb" => <<~RUBY,
      module Trail
        def trail = logger.info(trail_name)
        def only_one = shout
        def misspelled = loger.info("trail")
      end
    RUBY
    "app/services/signed.rb" => <<~RUBY,
      module Signed
        def signature = signer.upcase
        def only_one = shout
        def misspelled = sigher
      end
    RUBY
    "app/services/one_mailer.rb" => <<~RUBY,
      class OneMailer < ReceiptMailer
        include Signed
        include Trail
        def signer = "one"
        def trail_name = "one"
        def shout = "one"
      end
    RUBY
    "app/services/other_mailer.rb" => <<~RUBY,
      class OtherMailer < ReceiptMailer
        include Signed
        def signer = "other"
      end
    RUBY
    "app/services/tools.rb" => <<~RUBY
      module Tools
        extend self
        def saw = blade
        def blade = blad
      end
    RUBY
  }.freeze

  def test_each_holder_answers_the_calls_of_its_module
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      FILES.each do |path, text|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), text)
      end
      order = File.join(dir, "app/models/order.rb")
      File.write(order, File.read(order).sub(/^class Order.*\n/) do |line|
        "#{line}  extend FoundByNote\n  include Trail\n  include Stamped\n  include KeptNote\n  def trail_name = \"order\"\n  private def own_note = 1\n"
      end)
      customer = File.join(dir, "app/models/customer.rb")
      File.write(customer, File.read(customer).sub(/^class Customer.*\n/) { "#{_1}  include Stamped\n" })
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      found = FILES.keys.flat_map { |path| out.lines.filter_map { _1[/\A(#{Regexp.escape(path)}:\d+):.*\[error\].*(does not have method .*)$/] && "#{File.basename($1)} #{$2}" } }
      assert_equal <<~TEXT, found.join("\n") + "\n", out + err
        found_by_note.rb:3 does not have method `wher`
        stamped.rb:5 does not have method `ordr`
        kept_note.rb:3 does not have method `own_noot`
        trail.rb:3 does not have method `shout`
        trail.rb:4 does not have method `loger`
        signed.rb:3 does not have method `shout`
        signed.rb:4 does not have method `sigher`
        tools.rb:4 does not have method `blad`
      TEXT
    end
  end
end
