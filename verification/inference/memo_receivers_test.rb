# frozen_string_literal: true

require "minitest/autorun"
require_relative "memo_receivers"

class MemoReceiversTest < Minitest::Test
  def test_owner_boundaries
    src = <<~RUBY
      class Base; end
      class Box < Base
        def item; @item ||= Item.new; end
      end
    RUBY
    cases = {
      "module M; class Peer; def write; @item = 1; end; end; end" => false,
      "class Peer < Base; def write; @item = 1; end; end" => false,
      "class Child < Box; def write; @item = 1; end; end" => true,
      "class Other < Unknown; def write; @item = 1; end; end" => true,
      "module M; def write; @item = 1; end; end" => true,
      "class Peer; def write; box.instance_eval { @item = 1 }; end; end" => true,
      "class Box; def write; @item = 1; end; end" => true
    }
    cases.each do |other, blocked|
      rows = MemoReceivers.scan("app/box.rb" => src, "lib/other.rb" => other)
      assert_equal blocked, rows.fetch(0).last.include?(:direct), other
    end
  end
end
