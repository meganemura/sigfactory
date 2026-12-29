# frozen_string_literal: true

require "minitest/autorun"
require_relative "response_inputs"

class ResponseInputsTest < Minitest::Test
  def eligible(text, owner = nil)
    call = Prism.parse(text).value.statements.body.last
    owner ||= Chain::ResponseInputs::OWNERS.fetch(call.name)
    Chain::ResponseInputs.eligible?(call, [owner, false, call.name.to_s])
  end

  def test_require_owner_and_literal_status
    assert eligible("head :ok")
    refute eligible("head :ok", "::Shop")
    refute eligible("shop.head :ok")
    assert eligible("redirect_to shop_path, status: :found")
    refute eligible("redirect_to shop_path, status: code")
    refute eligible("redirect_to **options")
  end

  def test_render_is_not_one_return_contract
    assert eligible('render plain: "open"')
    refute eligible("render json: shop")
    refute eligible("render plain: shop")
    refute eligible("render **options")
    refute eligible('render "shop", "other"')
  end
end
