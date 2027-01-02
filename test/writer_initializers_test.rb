# frozen_string_literal: true

require "test_helper"
require "sigfactory/names/writer_initializers"
require "sigfactory/keyed_writers"

class WriterInitializersTest < Minitest::Test
  def classes(text) = Sigfactory::WriterInitializers.classes({ "library.rb" => text })

  def test_recognizes_each_and_for_keyword_writer_initializers
    each_lib = <<~RUBY
      class Form
        def initialize(**values)
          values.each { |name, value| public_send(:"\#{name}=", value) }
        end
      end
    RUBY
    for_lib = <<~RUBY
      module Filling
        def fill(values)
          for name in values.keys
            writer = name.to_s + "="
            __send__(writer, values[name])
          end
        end
      end

      class Form
        include Filling

        def initialize(**values)
          fill(values)
        end
      end
    RUBY
    assert_equal %w[Form], classes(each_lib)
    assert_equal %w[Form], classes(for_lib)
  end

  def test_rejects_unsafe_library_variants
    [
      # top-level class << Form
      "class Form\n  def initialize(**v)\n    v.each { |k, x| public_send(:\"\#{k}=\", x) }\n  end\nend\nclass << Form\n  def new(**v) = allocate\nend",
      # Hash.prepend
      "module Evil; def each; end; end\nHash.prepend(Evil)\nclass Form\n  def initialize(**v)\n    v.each { |k, x| public_send(:\"\#{k}=\", x) }\n  end\nend",
      # constant reassignment
      "Hash = Object\nclass Form\n  def initialize(**v)\n    v.each { |k, x| public_send(:\"\#{k}=\", x) }\n  end\nend",
      # variable shadowing in for loop
      "class Form\n  def initialize(**values)\n    for k in values.keys\n      k = k.to_s + '=';\n      __send__(k, values[k])\n    end\n  end\nend",
      # missing `=` suffix
      "class Form\n  def initialize(**v)\n    v.each { |k, x| public_send(:\"\#{k}\", x) }\n  end\nend"
    ].each { |text| assert_empty classes(text), text }
  end

  def test_filter_for_app_disqualifies_reopens_and_overrides
    assert_equal %w[Form], Sigfactory::WriterInitializers.filter_for_app({ "a.rb" => "class Ticket < Form\n  attr_accessor :code\nend" }, %w[Form])
    assert_empty Sigfactory::WriterInitializers.filter_for_app({ "a.rb" => "class Ticket < Form\n  def public_send(n, v) = nil\nend" }, %w[Form])
    assert_empty Sigfactory::WriterInitializers.filter_for_app({ "a.rb" => "class Form; end" }, %w[Form])
    assert_empty Sigfactory::WriterInitializers.filter_for_app({ "a.rb" => "Form.prepend(Evil)" }, %w[Form])
  end

  def test_keyed_writers_hardening
    # send(:new, code: 7), allocate+send(:initialize), super(code: 7), and two `new` calls on one line all open code=.
    [
      "class Ticket < Form\n  attr_accessor :code\nend\nTicket.new(code: 'ok')\nTicket.send(:new, code: 7)",
      "class Ticket < Form\n  attr_accessor :code\nend\nTicket.new(code: 'ok')\nTicket.allocate.send(:initialize, code: 7)",
      "class Ticket < Form\n  attr_accessor :code\nend\nclass VIP < Ticket\n  def initialize = super(code: 7)\nend",
      "class Price\n  def initialize(code:) = @code = code\nend\nclass Ticket < Form\n  attr_accessor :code\nend\nPrice.new(code: 'ok'); Ticket.new(code: 7)"
    ].each do |text|
      kw = Sigfactory::KeyedWriters.new({ "a.rb" => text }, writer_inits: Set["Form"])
      refute_nil kw.why("code=", ["Form"], ["Ticket"], {}), text
    end

    # Plain constructor rejects custom self.new, default param side effects, mixins, and Class.new subclasses.
    [
      "class Price\n  def self.new(**r) = allocate\n  def initialize(a:) = @a = a\nend\nclass Coupon < ApplicationRecord\n  attr_accessor :token\nend\nmodule M; def method_missing(n, *a); super; end; end\nPrice.new(**row)",
      "class Price\n  def initialize(a: Coupon.first.update(token: 7)) = @a = a\nend\nclass Coupon < ApplicationRecord\n  attr_accessor :token\nend\nmodule M; def method_missing(n, *a); super; end; end\nPrice.new(**row)",
      "module Mix; end\nclass Price\n  prepend Mix\n  def initialize(a:) = @a = a\nend\nclass Coupon < ApplicationRecord\n  attr_accessor :token\nend\nmodule M; def method_missing(n, *a); super; end; end\nPrice.new(**row)"
    ].each do |text|
      kw = Sigfactory::KeyedWriters.new({ "a.rb" => text })
      refute_nil kw.why("token=", ["ActiveRecord::Base"], ["Coupon"], {}), text
    end

    # A plain non-model class with a clean initializer does NOT open Coupon#token= even with unrelated method_missing.
    clean = "class Price\n  def self.all(rows) = rows.map { |r| new(**r) }\n  def initialize(name:, amount:)\n    @name = name\n    @amount = amount\n  end\nend\nclass Coupon < ApplicationRecord\n  attr_accessor :token\nend\nmodule M; def method_missing(n, *a); super; end; end"
    kw_clean = Sigfactory::KeyedWriters.new({ "a.rb" => clean })
    assert_nil kw_clean.why("token=", ["ActiveRecord::Base"], ["Coupon"], {})
  end
end
