# frozen_string_literal: true

CASES = %w[none include prepend].product(%w[answer forward]).map do |mode, method|
  source = <<~SRC
    module Replacement
      def answer
        @token = "changed"
      end
    end
    class Base
      def answer
        1
      end
    end
    class Middle < Base
      #{"class << self; alias attach #{mode}; end" unless mode == "none"}
      def initialize
        @token = 1
      end
      def answer
        super
        @token
      end
      def forward
        answer
        @token
      end
    end
    class Child < Middle
    end
    class Installer
      def self.run
        #{"Middle.attach(Replacement)" unless mode == "none"}
      end
    end
  SRC
  ["#{mode} #{method}", source, "Installer.run; Child.new.#{method}", "Middle##{method}"]
end
