# frozen_string_literal: true

# An exception class of the app whose only constructor in app code passes a
# Symbol code, rescued by Rails' rescue_from.
DECLINED = <<~RUBY
  # frozen_string_literal: true

  class Payments::Declined < KeyError
    def self.insufficient_funds(text = nil) = new(:insufficient_funds, text || "Insufficient funds")

    attr_reader :code

    def initialize(code, text = nil)
      @code = code
      super(text || code.to_s)
    end

    def label = code
  end
RUBY

TIMEOUT_ERROR = <<~RUBY
  # frozen_string_literal: true

  class Payments::TimeoutError < StandardError
    def self.expired(text = nil) = new(:expired, text || "Expired")

    attr_reader :code

    def initialize(code, text = nil)
      @code = code
      super(text || code.to_s)
    end

    def label = code
  end
RUBY

WRAPPED_ERROR = <<~RUBY
  # frozen_string_literal: true

  class Payments::WrappedError < StandardError
    def self.bad(text = nil) = new(:bad, text || "Bad")

    attr_reader :code

    def initialize(code, text = nil)
      @code = code
      super(text || code.to_s)
    end

    def label = code
  end
RUBY

DIRECT_EXCEPTION_ERROR = <<~RUBY
  # frozen_string_literal: true

  class Payments::DirectExceptionError < StandardError
    def self.bad(text = nil) = new(:bad, text || "Bad")

    attr_reader :code

    def initialize(code, text = nil)
      @code = code
      super(text || code.to_s)
    end

    def label = code
  end
RUBY

CONTROLLER = <<~RUBY
  # frozen_string_literal: true

  class DeclinesController < ActionController::Base
    rescue_from Payments::Declined, with: :handle_declined

    def show
      raise(Payments::Declined.insufficient_funds)
    end

    def raise_class
      raise(Payments::TimeoutError, "timed out")
    end

    def handed_to_library
      Payments::WrappedError.tap { raise(_1, "wrapped") }
    end

    def direct_exception
      raise(Payments::DirectExceptionError.exception("direct"))
    end

    def labels
      [
        Payments::Declined.insufficient_funds.label,
        Payments::TimeoutError.expired.label,
        Payments::WrappedError.bad.label,
        Payments::DirectExceptionError.bad.label
      ]
    end

    private

    def handle_declined(error) = render(plain: error.label.to_s)
  end
RUBY

SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/services/payments/declined.rb" => DECLINED,
    "app/services/payments/timeout_error.rb" => TIMEOUT_ERROR,
    "app/services/payments/wrapped_error.rb" => WRAPPED_ERROR,
    "app/services/payments/direct_exception_error.rb" => DIRECT_EXCEPTION_ERROR,
    "app/controllers/declines_controller.rb" => CONTROLLER
  }
}.freeze

CASES = [
  ["EX0 rescued by rescue_from", nil, ":insufficient_funds", "Payments::Declined#label"],
  ["EX1 raise class with message", nil, "\"timed out\"", "Payments::TimeoutError#label"],
  ["EX2 class handed to tap and raised", nil, "\"wrapped\"", "Payments::WrappedError#label"],
  ["EX3 class.exception called directly", nil, "\"direct\"", "Payments::DirectExceptionError#label"]
].freeze
