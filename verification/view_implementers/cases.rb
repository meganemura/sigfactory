# frozen_string_literal: true

# One case a way for an object to run CardHelper#card with a badge of its own.
# `run` is an expression in the app, `test` a file of its tests; `target` is
# the method renamed, BadgeHelper#badge where it is not given.
helper_case = ->(body, name: "CardHelperTest", head: "") { <<~R }
  # frozen_string_literal: true

  require "test_helper"

  #{head}class #{name} < ActionView::TestCase
  #{body.gsub(/^(?=.)/, "  ")}
  end
R
helper_test = "test/helpers/card_helper_test.rb"
{
  # --- the ordinary app: a list should open these
  plain: { files: {}, run: 'CardsController.render(:show)' },
  test_plain: { files: { "test/helpers/card_helper_test.rb" => <<~'R' }, test: "test/helpers/card_helper_test.rb" },
    # frozen_string_literal: true

    require "test_helper"

    class CardHelperTest < ActionView::TestCase
      include BadgeHelper

      test "a card shows its badge" do
        assert_equal "card(badge:a)", card("a")
      end
    end
  R
  test_stub: { files: { "test/helpers/card_helper_test.rb" => <<~'R' }, test: "test/helpers/card_helper_test.rb" },
    # frozen_string_literal: true

    require "test_helper"

    class CardHelperTest < ActionView::TestCase
      test "a card shows its badge" do
        assert_equal "card(stub:a)", card("a")
      end

      private

      # The badge has its own test.
      def badge(text) = "stub:#{text}"
    end
  R
  # --- a test of Action View is the self of the helper it tests
  test_includes: { files: { helper_test => helper_case.(%(include BadgeHelper\n\ntest("card") { assert_equal "card(badge:a)", card("a") })) }, test: helper_test },
  test_view_def: { files: { helper_test => helper_case.(%(test("card") do\n  def view.badge(text) = "stub:\#{text}"\n\n  assert_equal "card(stub:a)", view.card("a")\nend)) }, test: helper_test },
  test_view_extend: { files: { helper_test => helper_case.(%(test("card") do\n  view.extend(PlainBadge)\n  assert_equal "card(plain:a)", view.card("a")\nend), head: %(module PlainBadge\n  def badge(text) = "plain:\#{text}"\nend\n\n)) }, test: helper_test },
  test_view_define: { files: { helper_test => helper_case.(%(test("card") do\n  view.define_singleton_method(:badge) { |text| "stub:\#{text}" }\n  assert_equal "card(stub:a)", view.card("a")\nend)) }, test: helper_test },
  test_helper_method: { files: { helper_test => helper_case.(%(helper_method :badge\n\ntest("card") { assert_equal "card(test:a)", view.card("a") }\n\nprivate\n\ndef badge(text) = "test:\#{text}")) }, test: helper_test },
  test_helper_block: { files: { helper_test => helper_case.(%(helper do\n  def badge(text) = "block:\#{text}"\nend\n\ntest("card") { assert_equal "card(block:a)", view.card("a") })) }, test: helper_test },
  # --- another module or a method of its own on a view, in the app
  view_context_extend: { files: { "app/controllers/cards_controller.rb" => <<~R, "app/services/plain_badge.rb" => <<~S }, run: 'CardsController.render(:show)' },
    # frozen_string_literal: true

    class CardsController < ApplicationController
      def show = render(:show)

      def view_context = super.extend(PlainBadge)
    end
  R
    # frozen_string_literal: true

    module PlainBadge
      def badge(text) = "plain:\#{text}"
    end
  S
  view_context_def: { files: { "app/controllers/cards_controller.rb" => <<~R }, run: 'CardsController.render(:show)' },
    # frozen_string_literal: true

    class CardsController < ApplicationController
      def show = render(:show)

      def view_context
        view = super
        def view.badge(text) = "own:\#{text}"
        view
      end
    end
  R
  view_context_class: { files: { "app/controllers/cards_controller.rb" => <<~R }, run: 'CardsController.render(:show)' },
    # frozen_string_literal: true

    class CardsController < ApplicationController
      def self.view_context_class
        @view_context_class ||= Class.new(super) do
          def badge(text) = "class:\#{text}"
        end
      end

      def show = render(:show)
    end
  R
  helper_at_run: { files: { "app/controllers/cards_controller.rb" => <<~R, "app/services/plain_badge.rb" => <<~S }, run: 'CardsController.plain!; CardsController.render(:show)' },
    # frozen_string_literal: true

    class CardsController < ApplicationController
      def self.plain! = helper(PlainBadge)

      def show = render(:show)
    end
  R
    # frozen_string_literal: true

    module PlainBadge
      def badge(text) = "plain:\#{text}"
    end
  S
  helper_block: { files: { "app/controllers/cards_controller.rb" => <<~R }, run: 'CardsController.render(:show)' },
    # frozen_string_literal: true

    class CardsController < ApplicationController
      helper do
        def badge(text) = "block:\#{text}"
      end

      def show = render(:show)
    end
  R
  helper_method: { files: { "app/controllers/cards_controller.rb" => <<~R }, run: 'CardsController.render(:show)' },
    # frozen_string_literal: true

    class CardsController < ApplicationController
      helper_method :badge

      def show = render(:show)

      private

      def badge(text) = "controller:\#{text}"
    end
  R
  proxy_def: { files: { "app/services/card_text.rb" => <<~R }, run: 'CardText.new.to_s' },
    # frozen_string_literal: true

    # Shows a card outside a request.
    class CardText
      def to_s
        view = ApplicationController.helpers.dup
        def view.badge(text) = "text:\#{text}"
        view.extend(CardHelper).card("a")
      end
    end
  R
  proxy_singleton: { files: { "app/services/card_text.rb" => <<~R }, run: 'CardText.new.to_s' },
    # frozen_string_literal: true

    # Shows a card outside a request.
    class CardText
      def to_s
        view = ApplicationController.helpers
        class << view
          def badge(text) = "text:\#{text}"
        end
        view.card("a")
      end
    end
  R
  # --- another object that holds the module or its method
  includer: { files: { "app/services/card_text.rb" => <<~R }, run: 'CardText.new.card("a")' },
    # frozen_string_literal: true

    class CardText
      include CardHelper

      def badge(text) = "text:\#{text}"
    end
  R
  class_new: { files: { "app/services/card_text.rb" => <<~R }, run: 'CardText.build.new.card("a")' },
    # frozen_string_literal: true

    module CardText
      def self.build
        Class.new do
          include CardHelper

          def badge(text) = "text:\#{text}"
        end
      end
    end
  R
  bind_call: { files: { "app/services/card_text.rb" => <<~R }, run: 'CardText.new.to_s' },
    # frozen_string_literal: true

    class CardText
      def to_s = CardHelper.instance_method(:card).bind_call(self, "a")

      def badge(text) = "text:\#{text}"
    end
  R
  extend_self: { files: { "app/helpers/card_helper.rb" => <<~R }, run: 'CardHelper.card("a")' },
    # frozen_string_literal: true

    module CardHelper
      extend self

      def card(text) = "card(\#{badge(text)})"

      def self.badge(text) = "module:\#{text}"
    end
  R
  module_function: { files: { "app/helpers/card_helper.rb" => <<~R }, run: 'CardHelper.card("a")' },
    # frozen_string_literal: true

    module CardHelper
      module_function

      def card(text) = "card(\#{badge(text)})"

      def self.badge(text) = "module:\#{text}"
    end
  R
  refined: { files: { "app/helpers/card_helper.rb" => <<~R, "app/services/plain_badge.rb" => <<~S }, run: 'CardsController.render(:show)' },
    # frozen_string_literal: true

    module CardHelper
      using PlainBadge

      def card(text) = "card(\#{badge(text)})"
    end
  R
    # frozen_string_literal: true

    module PlainBadge
      refine ActionView::Base do
        def badge(text) = "refined:\#{text}"
      end
    end
  S
  # --- views no facts name
  shadowed_in_app: { files: { "app/controllers/application_controller.rb" => <<~R }, target: "ApplicationController#badge", run: '[CardsController.render(:show), Class.new(ActionController::Base).render(inline: "<%= card(1) %>")].join(" ")' },
    # frozen_string_literal: true

    class ApplicationController < ActionController::Base
      helper_method :badge

      private

      def badge(text) = "controller:\#{text}"
    end
  R
  view_missing: { files: { "app/controllers/cards_controller.rb" => <<~R }, run: 'CardsController.render(:show)' },
    # frozen_string_literal: true

    class CardsController < ApplicationController
      Shown = Struct.new(:view) do
        include CardHelper

        def badge(text) = "shown:\#{view}\#{text}"
      end

      def show = render(plain: Shown.new("v").card("a"))
    end
  R
  # --- found in the second round
  controller_helper_method: { target: "ApplicationController#shade", files: { "app/controllers/application_controller.rb" => <<~R, "app/helpers/card_helper.rb" => <<~S }, run: 'CardsController.render(:show)' },
    # frozen_string_literal: true

    class ApplicationController < ActionController::Base
      helper_method :shade

      private

      def shade = "grey"
    end
  R
    # frozen_string_literal: true

    module CardHelper
      def card(text) = "card(\#{shade} \#{text})"
    end
  S
  nearer_in_app: { files: { "app/controllers/application_controller.rb" => <<~R }, run: '[CardsController.render(:show), Class.new(ActionController::Base).render(inline: "<%= card(1) %>")].map { _1.to_s.strip }.join(" ")' },
    # frozen_string_literal: true

    class ApplicationController < ActionController::Base
      helper_method :badge

      private

      def badge(text) = "controller:\#{text}"
    end
  R
  template_def: { files: { "app/views/cards/show.html.erb" => %(<% def badge(text) = "template:\#{text}" %><%= card("a") %>\n) }, run: 'CardsController.render(:show)' },
  test_includes_h: { files: { helper_test => <<~R }, test: helper_test },
    # frozen_string_literal: true

    require "test_helper"

    class CardTextTest < ActiveSupport::TestCase
      include CardHelper

      test("card") { assert_equal "card(stub:a)", card("a") }

      private

      def badge(text) = "stub:\#{text}"
    end
  R
  test_stub_above: { files: { "test/support/helper_case.rb" => <<~S, helper_test => <<~R }, test: helper_test },
    # frozen_string_literal: true

    require "test_helper"

    class HelperCase < ActionView::TestCase
      private

      def badge(text) = "stub:\#{text}"
    end
  S
    # frozen_string_literal: true

    require "support/helper_case"

    class CardHelperTest < HelperCase
      test("card") { assert_equal "card(stub:a)", card("a") }
    end
  R
  test_stub_module: { files: { "test/support/plain_badge.rb" => <<~S, helper_test => <<~R }, test: helper_test },
    # frozen_string_literal: true

    module PlainBadge
      def badge(text) = "stub:\#{text}"
    end
  S
    # frozen_string_literal: true

    require "test_helper"
    require "support/plain_badge"

    class CardHelperTest < ActionView::TestCase
      include PlainBadge

      test("card") { assert_equal "card(stub:a)", card("a") }
    end
  R
  define_from: { files: { "app/services/card_text.rb" => <<~R }, run: 'CardText.new.shown("a")' },
    # frozen_string_literal: true

    class CardText
      define_method(:shown, CardHelper.instance_method(:card))

      def badge(text) = "text:\#{text}"
    end
  R
  gem_controller: { files: { "config/application.rb" => :engine, "app/views/badge_engine/pages/show.html.erb" => %(<%= card("a") %>\n) }, run: 'BadgeEngine::PagesController.render(:show)' },
}
