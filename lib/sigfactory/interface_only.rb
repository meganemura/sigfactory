# frozen_string_literal: true
# rbs_inline: enabled

module Sigfactory
  # Pure: a type as text in, whether it holds an interface that says which
  # methods a body asks of a value out. Such an interface is named `_Needs`
  # or `_Needs_` with more after it. It gives no class, and what a call on
  # it returns is untyped, so nothing it types is counted with a class.
  #
  # It reads text and needs no gem: the counts of the targets run without
  # the bundle, and all of them have to know the name the same way.
  module InterfaceOnly
    # The name, alone or after a namespace. Not a symbol (`:_Needs_label`)
    # or a key of a record (`_Needs_label:`), which only spell it.
    NAME = /(?:(?<![\w:])|::)_Needs(?:_\w+)?(?!\w|\s*:)/ #: Regexp
    # The name of any interface: an underscore and a capital letter.
    ANY = /(?:(?<![\w:])|::)_[A-Z]\w*(?!\w|\s*:)/ #: Regexp
    STRING = /"(?:\\.|[^"\\])*"/ #: Regexp

    # @rbs type: String?
    #: (String?) -> bool
    def self.in?(type) = !type.nil? && type.include?("_Needs") && type.gsub(STRING, '""').match?(NAME)

    # Whether the type holds an interface of any name, as `_ToStr`,
    # `Array[_Reads]`, or the `_Answers_*` that sigfactory writes too.
    # @rbs type: String?
    #: (String?) -> bool
    def self.any?(type) = !type.nil? && type.include?("_") && type.gsub(STRING, '""').match?(ANY)
  end
end
