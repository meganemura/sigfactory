# frozen_string_literal: true

require "test_helper"

class PatchFormsTest < Minitest::Test
  def test_only_a_new_untyped_query_result
    body = "def query = params[:q]"
    assert_includes rewrite(body), '`"#{params[:q]}"`'
    assert_nil rewrite(body, added: Set.new)
    assert_nil rewrite(body, previous: "untyped")
    assert_nil rewrite(body, result: "String")
    assert_nil rewrite("def query = params[:q].to_s")
    assert_nil rewrite("def query = params[:id]")
    assert_nil rewrite("def query = params[:q]", path: "app/models/search.rb")
  end

  def test_all_the_names_in_a_computed_call_are_known
    body = <<~'RUBY'
      def query(order, paid)
        state = paid ? "paid" : "due"
        order.public_send("mark_as_#{state}")
      end
    RUBY
    assert_nil rewrite(body, added: Set[4], receiver: "untyped")
    assert_nil rewrite(body, added: Set[4], override: true)
    assert_nil rewrite(body + "class Order\n  alias public_send dispatch\nend\n", added: Set[4])
    assert_nil rewrite(body, added: Set[4], parent: "BasicObject")
    assert_nil rewrite(body, added: Set[4], parent: "Proxy")
    assert_nil rewrite(body, before: "Order = Class.new(BasicObject)", added: Set[5])
    assert_nil rewrite(body, before: "if true; class Order < BasicObject; end; end", added: Set[5])
    overrides = [
      "def method_missing(*) = 42",
      "alias_method(\n :public_send, :route)",
      "define_method(\n 'public_send') { 42 }",
      "define_method(name) { 42 }",
      "send(:alias_method, :public_send, :route)",
      "send(:alias_method, :public.to_s + '_send', :route)",
      "__send__(:define_method, :public_send) { 42 }",
      "method(:alias_method).call('public_send', :route)",
      "class_eval('alias public_send route')"
    ]
    overrides.each do |override|
      assert_nil rewrite(body, extra: override, added: Set[4])
    end
    fix = rewrite(body, extra: "alias_method(:ship, :route)", added: Set[4])
    assert_includes fix, 'when "paid" then order.mark_as_paid'
    assert_includes fix, 'when "due" then order.mark_as_due'
    assert_includes fix, "else raise ArgumentError"
    assert_nil rewrite(body.sub('paid ? "paid" : "due"', 'params[:state]'), added: Set[4])
  end

  private

  def rewrite(body, before: nil, parent: nil, extra: "", override: false, receiver: "Order", added: Set[2], previous: nil, result: "untyped", path: "app/controllers/search_controller.rb")
    text = { path => "class SearchController\n#{body}\nend\nclass Order#{" < #{parent}" if parent}\n  #{extra}\nend\n" }
    text[path] = "#{before}\n#{text.fetch(path)}" if before
    signature = ->(type) { "class SearchController\n  def query: (#{receiver} order, bool paid) -> #{type}\nend\nclass Order\n#{"  def public_send: (String) -> Integer\n" if override}  def mark_as_paid: () -> String\n  def mark_as_due: () -> String\nend\n" }
    rows = Sigfactory::PatchedSignatures.rows(before: {}, after: text,
      signed_before: previous ? [signature.call(previous)] : [], signed_after: [signature.call(result)],
      decisions: Sigfactory::Results::NONE, added: { path => added })
    row = rows.fetch(0)
    row.rewrite
  end
end
