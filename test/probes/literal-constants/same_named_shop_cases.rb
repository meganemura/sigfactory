# A constant of the app's own that has the name of one that a library holds,
# read in a place that gives the library's. Net::HTTP holds each name used
# here. test/literal_constants_shop_test.rb has the control: a class of the
# app that no such read reaches keeps the type.
SHOP = {
  "write" => {
    # A module of the app opens the library's class: Ruby looks in the class
    # itself before the module around it, whose name the class does not show.
    "app/models/opened.rb" => <<~SRC,
      require "net/http"
      module Opened
        SSL_IVNAMES = 5
        class ::Net::HTTP
          def self.opened_names = SSL_IVNAMES
        end
        class Net::HTTP::Get
        end
        class Net::HTTP
          def self.names_inside = SSL_IVNAMES
        end
        def self.names = Net::HTTP.names_inside
        def self.full = Net::HTTP.opened_names
      end
    SRC
    # A class below the library's in a module of the app: the module around
    # comes first, and a path to the class goes to its ancestors.
    "app/models/lowered.rb" => <<~SRC,
      require "net/http"
      module Lowered
        module Kept
          SSL_ATTRIBUTES = 5
        end
        class Low < Net::HTTP
          def self.attributes = SSL_ATTRIBUTES
        end
        def self.attributes = Low.attributes
        def self.later = Low.include(Kept)
      end
    SRC
    # The library's class gets the app's module.
    "app/models/handed.rb" => <<~SRC,
      require "net/http"
      module Handed
        module Kept
          IDEMPOTENT_METHODS_ = 5
        end
        class Low < Net::HTTP
          def self.codes = self::IDEMPOTENT_METHODS_
        end
        def self.codes = Low.codes
        def self.later = Net::HTTP.include(Kept)
      end
    SRC
    "lib/patches/unloaded_names.rb" => <<~SRC
      class UnloadedNames < Net::HTTP
        include Handed::Kept
      end
    SRC
  }
}.freeze
CASES = [
  ["opened by its full name", nil, "[:@ca_file]", "Opened.full"],
  ["opened in the module", nil, "[:@ca_file]", "Opened.names"],
  ["below", nil, "[:ca_file]", "Lowered.attributes"],
  ["handed", nil, "%w[GET]", "Handed.codes"]
].freeze
