# frozen_string_literal: true

require "test_helper"

class DeclaredGuardsTest < Minitest::Test
  def test_filters_and_early_returns_guard_declared_variables_only_where_they_run
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      FileUtils.mkdir_p(File.join(dir, "app/controllers"))
      File.write(File.join(dir, "app/controllers/cards_controller.rb"), <<~RUBY)
        class CardsController < ActionController::Base
          before_action :load_order, only: :show
          def show
            render json: @order.note
          end
          def edit
            render json: @order.note
          end
          private
          def load_order
            @order = Order.find_by(id: params[:id])
            head :not_found if @order.nil?
          end
        end
      RUBY
      File.write(File.join(dir, "app/mailers/cards_mailer.rb"), <<~RUBY)
        class CardsMailer < ActionMailer::Base
          def receipt
            return if @order.blank?
            mail(to: "a@example.com", subject: @order.note)
          end
          def other
            mail(to: "a@example.com", subject: @order.note)
          end
        end
      RUBY
      File.write(File.join(dir, "sig/cards.rbs"), <<~RBS)
        class CardsController
          @order: ::Order?
        end
        class CardsMailer
          @order: ::Order?
        end
      RBS
      { "Parcel" => "lines", "BadParcel" => "liness" }.each do |name, key|
        File.write(File.join(dir, "app/models", name == "Parcel" ? "parcel.rb" : "bad_parcel.rb"), <<~RUBY)
          #{name} = Data.define(:lines) do
            def initialize(lines:)
              super(#{key}: lines.to_a.freeze)
            end
          end
        RUBY
      end
      status, out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, [out, err].join
      status, out, err = Shop.sigfactory(dir, "check", "--strict")
      assert_equal 1, status, [out, err].join
      assert_equal ["bad_parcel.rb:3"], (out + err).scan(/(?:bad_)?parcel\.rb:\d+(?=:.*Unexpected keyword argument)/), [out, err].join
      assert_equal %w[cards_controller.rb:7 cards_mailer.rb:7], (out + err).scan(/cards_\w+\.rb:\d+(?=:.*does not have method `note`)/).sort, [out, err].join
    end
  end
end
