# frozen_string_literal: true
# rbs_inline: enabled

require "digest"
require "prism"
require "rbconfig"
require "set"
require_relative "library_cache"
require_relative "tree_digest"

module Sigfactory
  # Says, inside a booted app, what `x.nil?` and its like give for any x at
  # all: every body that answers the name in the process is read, and the
  # answer is the union of what they give. A name with one body that is not
  # read to its end is held, with the place of that body.
  #
  # A body answers a name in two ways: a class or a module defines it, or a
  # class has no public method of the name and answers it by method_missing.
  # The second is asked of each class and not of its ancestors, since a proxy
  # may keep Kernel and undefine its methods.
  #
  # The reader knows Prism and nothing of Rails. It lists the forms that show
  # what a body gives, never the ones that are strange, so another form holds
  # the name. EveryValue asks the app's texts what the boot does not show.
  class EveryAnswer
    # The names, each with how many arguments a call passes.
    NAMES = {
      "!" => 0, "!=" => 1, "equal?" => 1, "is_a?" => 1, "kind_of?" => 1, "instance_of?" => 1, "nil?" => 0, "present?" => 0, "blank?" => 0,
      "==" => 1, "eql?" => 1
    }.freeze #: Hash[String, Integer]

    MISSING = "method_missing" #: String

    # What Ruby's own methods, and those of a compiled library, give. No text
    # of theirs is there to read. Array#empty? is what Array#blank? is an
    # alias of. Active Record's promise takes Kernel's `is_a?` for itself,
    # and the two classes of the AWS SDK are a Hash and an Array. Ruby 4.1
    # gives nil, true, false, and IO::Buffer an `==` of their own.
    COMPILED = %w[
      BasicObject#! BasicObject#!= BasicObject#equal? Kernel#is_a? Kernel#kind_of? Kernel#instance_of? Kernel#nil? NilClass#nil?
      Hash#empty? Array#empty? Symbol#empty? String#empty? Nokogiri::XML::Node#blank?
      Array#== BasicObject#== BigDecimal#== Comparable#== Complex#== Data#== Digest::Instance#== FalseClass#== Enumerator::ArithmeticSequence#== Exception#==
      FFI::Pointer#== Float#== Hash#== IO::Buffer#== Integer#== MatchData#== Method#== Module#== NameError::message#== NilClass#== OpenSSL::ASN1::ObjectId#== OpenSSL::BN#==
      OpenSSL::PKey::EC::Group#eql? OpenSSL::PKey::EC::Point#eql? OpenSSL::SSL::Session#== OpenSSL::X509::Certificate#== Pathname#== Proc#== Process::Status#== Random#==
      Range#== Rational#== Regexp#== Set#== String#== Struct#== Symbol#== TrueClass#== UnboundMethod#== TZInfo::Timestamp#== Parser::Source::Range#== ActionView::LookupContext::DetailsKey#equal?
      Array#eql? BigDecimal#eql? Complex#eql? Data#eql? Date#eql? Enumerator::ArithmeticSequence#eql? Float#eql? Hash#eql? Kernel#eql? MatchData#eql? Method#eql? Numeric#eql?
      OpenSSL::BN#eql? OpenSSL::X509::Name#eql? Pathname#eql? Proc#eql? Range#eql? Regexp#eql? Set#eql? String#eql? Struct#eql? Time#eql? UnboundMethod#eql?
      ActiveRecord::Promise#is_a? Aws::Xml::DefaultMap#empty? Aws::Xml::DefaultList#empty?
    ].to_set.freeze #: Set[String]

    # The methods that only raise.
    RAISING = /\A(?:BasicObject#method_missing|Ractor::MovedObject#.+)\z/ #: Regexp

    # The bodies that someone read and that the reader does not follow, by
    # the digest of the def, each with why it gives true or false.
    REVIEWED = {
      # Module#== answers for a class, and Kernel#is_a? raises for the rest.
      "ActiveSupport::TimeWithZone#is_a?" => %w[cefc38a5453f268888632d69ca993d640fb07508a73a4667f0ceb8dda064896e],
      "ActiveSupport::Duration#is_a?" => %w[4dfa0cec8a62455acc25f18605e17999b471a0fe5627c2cb32e7e0b9752b8f0f],
      "ActiveSupport::Duration#instance_of?" => %w[f894d3b78caf24b15f4aba398485b2cc8e8821e0907cb93b465e6fb0e8e52ebd],
      # String#empty? and Regexp#match?.
      "String#blank?" => %w[a5fd1bef5f3e4bb1edb8d541d792677d83b599621d64eb7327786bcd72b43592 30a7241685a34e032a753fde1f6be4cb51900081c0326a12415567d004595c4e 10078fbb3a36349eec00d5e13dd90ae4dc967bb4a00159d44a41cd75dec4dd23],
      # String#empty? of the path.
      "Pathname#blank?" => %w[c47bfe17e40091fa01e4ad584c56239b6de2f3cc2bce5dde6bd69fcb335c45db],
      # Array#empty? of a list that the initializer builds.
      "ActiveRecord::DatabaseConfigurations#empty?" => %w[29ecb4ccc972176e87daba329eda44d48cb2e27809cd3d2b75878190fb7fb97a],
      # Each hands the name on to the object it holds, and gives what that one
      # gives. Minitest's mock gives what a test told it to for a name that
      # the test spells, which EveryValue asks the texts for.
      "ConnectionPool::Wrapper#method_missing" => %w[3e8d46eba33e41633a7076082b41a7be37bea1a80d0d3ea428a4652fe0f8912c dd67554eb761889ccd5a006b91fe81d65632644b9c1899bdf3b43d4873c52ec8],
      "Bundler::ConnectionPool::Wrapper#method_missing" => %w[3e8d46eba33e41633a7076082b41a7be37bea1a80d0d3ea428a4652fe0f8912c],
      "Skiptrace::BindingLocations#method_missing" => %w[7fdcb0629565366dba9cbf9dd6b84b3b782a41b0db7a4931547ea78529e67c78],
      "RSpec::Rails::ViewRendering::EmptyTemplateResolver::ResolverDecorator#method_missing" => %w[eb76cefc7cc767525b27fd9dc0e1a757f95c76326216e767dc5ef8871ceaeddd],
      "RSpec::Matchers::MatcherDelegator#method_missing" => %w[2c5889586110cd265572e424b47664a19b2036769e4c031298caeb809e8b5d25],
      # It wraps what the matcher gives where that is a matcher itself, which
      # true, false, and nil are not.
      "RSpec::Matchers::AliasedMatcher#method_missing" => %w[a1fc94fa961c54bf6a928cfdd34a610a26711857d362b8c63fa54840011e2969],
      "Minitest::Mock#method_missing" => %w[
        74b1d5d47ed59bdee84d66e40d55ae76dbbed1fba0f07115ec4975b90dc94ddc 8ff2f383948af6d1df2cd88237f2dd6804bb20279dec1b2a48fc39db1d215c27
        f9a33e2c5ce3706cb3908d3c8ca3951dc9ecb7debeeee0e0ed9c95c6aaa8ecf7 fbf2af7a30b0af3a2daacb4a822da25b2f12c50b91a11c412c2bc8d0bb748fd3
        850e78290fa4da926f6d46ef74aebdc680f0bf92b845947ff7614ea09e1b1ff0
      ],
      # Module#== of a class, else what the method above gives.
      "Rake::FileList#is_a?" => %w[0f2d578c6480de3798a871d9e2fd1dae014cb7255213d19969eccf38f9bdddd4],
      "I18n::Backend::KeyValue::SubtreeProxy#is_a?" => %w[cfb776a133a5dc57ed0c95c06c4617a752766c30b90ec47ae0c27b7708575081],
      "I18n::Backend::KeyValue::SubtreeProxy#instance_of?" => %w[6544a8c496735d34ef48c772ad770eac0e26a8ce04ed7fe79ba48fdeb69a7c6f],
      "Zip::FileSystem::File::Stat#kind_of?" => %w[074e22358eb8d6db3365a1e3c55d1fbe2fcebe3a850df2078590de17ac770d21],
      "Zip::IOExtras::FakeIO#kind_of?" => %w[60199e4f1ace1cfa796487d3a973462867d7ab13d0edf8886c0d134ede377cde],
      "Pry::Method#is_a?" => %w[926cca6088c7d67fedfdaf022cd59c8988db9f14ff24a6dd3e5984b66eb97d4f],
      # File.exist?, and Array#any? of a list written there.
      "Gem::Package::FileSource#present?" => %w[49d997cce36a44c4d4b5741c6e3ca3e00cdcae1a9bf8fad668bcb19639b86b3f],
      "RSpec::Mocks::Implementation#present?" => %w[758d958eb5907fdd3f6bca5fcfd44c54c668e3b2fb4fc3508ba5651417a62314],
      # Array#include?, Array#all?, and a variable that initialize sets to
      # true or false.
      "Redis::Future#is_a?" => %w[e66ec3915e61c92091f1dd821c6e95582fc693a9e96c440df55220d6ffc25ac8],
      "Pry::Slop#present?" => %w[2dd2cbde0ae06ddaa2d024a225845b86562b87e41883048352c16096a1a9c81d],
      "UserAgent::Version#nil?" => %w[cc7b007d42dbdad0aaf21b52ec6e34dcb9ec48a536b0c81ea1c149d86d5a388c],
      # Array#empty? or String#empty? of a stripped word.
      "Launchy::Argv#blank?" => %w[6b0098112013ee702eb4f4e9ea8ed45cd036ae321219f1af43bedfe7a2d0675e],
      # String#== of names and paths, BasicObject#equal?, String#empty?,
      # Array#any? with a block, and an `||` that ends in false.
      "YARD::CodeObjects::Base#equal?" => %w[18439bc77553b1882cb0d1a9a0fe8ce7ddbcb8bfbb79896f354ad778cd319a5e],
      "YARD::CodeObjects::ExtraFileObject#==" => %w[dd5b6cb944f22fa700cab9cc4d6ddf9d2e4268a89ab565b663a75f8034a866f4],
      "YARD::Server::LibraryVersion#eql?" => %w[fa76be9859336d287c288f74faeec2a0e35f96af11843d12faa83af425092e81],
      "YARD::Tags::OverloadTag#is_a?" => %w[83f50584843c343e8931097de045edd38927ab08314ee49ea6dfab418a8c5bdc],
      "YARD::Docstring#blank?" => %w[8e6416803c9f9a3cf9ee36bcac4b9531ce26eeb455d0d57f3ee8974e4d12f421],
      # Each ends in Array#all?, Array#any?, a comparison, or a method of the
      # library that ends in one. Parser's joins comparisons with `&`.
      "Concurrent::ImmutableStruct#==" => %w[90457070a200db12aad0ac6cd0f012366a58c5732871e398a162f34cf302c8c3],
      "Concurrent::MutableStruct#==" => %w[630bf30c06336177e74a70f29baec5677e4f2496dcad46b1fd5e51c33df4a83b],
      "Concurrent::SettableStruct#==" => %w[630bf30c06336177e74a70f29baec5677e4f2496dcad46b1fd5e51c33df4a83b],
      "Mail::Field#==" => %w[8e1cdaac271e1c5656f281979971bbf1a7b8f1ed5cf71d875a867f6491a565c0],
      "Mime::Type#==" => %w[55483ac346967f22a274bb5aff0d30b10207923477a7e0a323ee0f5afa69a753 f0a989acb5598f8fcf5796a5280bd784e76a3e68e46a8c286b928f03d6b316e9],
      "OAuth::Signature::Base#==" => %w[7c607984ae5f3aa73d2b0300807ceebb32e9faa32507891d0eb376f97d0f7507],
      "OAuth::Signature::RSA::SHA1#==" => %w[63455bfc094d161d75aef0ac5d151145bd9ecb06c8cf4c39ecac2b0399d4651f],
      "Oj::Bag#eql?" => %w[90893ee4fc5226cf08884027f28f02818a9e8e3262aeedbfe84c4118de945308],
      "OpenSSL::HMAC#==" => %w[047b5fa16bf47ddca065ad70e1b8996c74579e3a86e4f96a8601db304b582e16],
      "Parser::Source::Map#==" => %w[97537ec32d880ab0a99842236c69d8fb66162822ea09acb5118f342b1a285713],
      "Pry::Code#==" => %w[e11d06a20f70c5d7e4df52f6c9eff60fbdce987ae74481894fb0a02873c5eb62],
      "RDoc::Markup::HardBreak#==" => %w[45e7e0c29d92c33865ddbff89879f98fe3245241fcce05683c98be85569bc4c6],
      "RSpec::Mocks::Proxy#==" => %w[578cc813e47e5c3f8517b0713d02ca79b8cc0879bc3636e2d7b54e7149222594],
      "Rake::LinkedList#==" => %w[cdf8c87a2ede6dbf0d65bf55ab7775fe7d405bc4873c236323e977273f42fa0a],
      "Regexp::Expression::Shared#==" => %w[17f123abc6d2e1c0cef726cce34856c0ce1f6e0acc5bd1c3c5d35e02c60ab152 14a13312fae162736ea60252d74bb1152889e76510e23ede58ed170c3d0d0918],
      "RuboCop::Cop::Offense#==" => %w[c046776caf33767f991a1506f324db923665e326bd4d7a5aac9114de9ba8569d],
      "RuboCop::RSpec::ExpectOffense::AnnotatedSource#==" => %w[8dc3c8590437342452dedd355220075742e9cc3e2b45e453054ae5ac328e7ada],
      "Sass::Script::Value::Base#==" => %w[bef59d952ef229ca8d1e34306f0d35cfe2f979ce40190a450937b8316a13602c],
      "Sass::Selector::AbstractSequence#eql?" => %w[343ff5bea60e634d4acb847322e842184067d828232599f7aab8c128f816e885],
      "Set#==" => %w[f0a2213cca30b1fcf43d6366f4d62dea147d640a42f839f76228041848aa1c11],
      "Set::SubclassCompatible#==" => %w[ca38833b5ddfb552c600508cf77a739621dc73adf8647c39e886d2ba14723998],
      "Set::SubclassCompatible#eql?" => %w[b2b2dec343d30c913f896b1aaea8c94b363cf90d664092ac8d42295d18e6503a],
      "Steep::Equatable#==" => %w[bb06377cbcded82392b7b59e7d67d1507fad8cee8f16df59248b2b432f224e19],
      "SuperDiff::Core::GemVersion#==" => %w[73781d88fde5cfa973032d63bce14bce38c31a5706adb403621e5782417acd25],
      "WebMock::Matchers::HashArgumentMatcher#==" => %w[bb2ab1346580e3ed339f17122491793e4e0166ad2c8ccd389f803314db9da8af],
      "Zip::DOSTime::JRubyCMP#==" => %w[bfce3b9a67e8dde2fe10c5275f26dd203f2368dc63f695db271b3228848f2d2a],
      "Zip::Entry#==" => %w[cbfbc1c1844ea8a5aa537af175e61e3278a36592d510230adeb3beea6b344439],
      "Gem::Specification#eql?" => %w[68a175aa44c2610c9a760e9d25aa9bbf2dff4e31e0560960b2b691100ff24b75],
      "Time#eql_with_coercion" => %w[85f8b0315441d1becfb337e0e0ce12c0f85a773ba794a668a6153a412fbf82b2],
      "Gem::Requirement#==" => %w[30d850cacf65d1879e2b1c075451ca848c479cf51bcae050223e627ecc8b19e1],
      # It gives nil only while its value stands for one that is not known
      # yet, in the statement that Active Record keeps for itself.
      "ActiveRecord::Relation::QueryAttribute#nil?" => %w[1f9638d9f7e59d93eaaf8c30276aab52ed70fe911879f5e3b022d83af74ade3c 0b35c9ff3469a5896f0b8eee94ff6650227054fee265aade333fd0ad717883b7]
    }.freeze #: Hash[String, Array[String]]

    # The compiled bodies that may give nil too: a converter gives it for an
    # object that is no converter.
    COMPILED_OR_NIL = %w[Encoding::Converter#==].freeze #: Array[String]

    # The names whose reviewed bodies ask one another.
    EQUALITIES = Set["==", "eql?"].freeze #: Set[String]

    # The methods that a library makes from a string, with the digest of the
    # file that makes them or of the one that opens the class. Concurrent
    # Ruby calls `super` under a lock, and the page number of will_paginate
    # hands the call on to its Integer.
    MADE = {
      "Concurrent::CRubySet#==" => %w[b0fb7e694d69300d66d0471aeec9b19d2db324d978f51a745b996fc4d22e4685],
      "Concurrent::CRubySet#eql?" => %w[b0fb7e694d69300d66d0471aeec9b19d2db324d978f51a745b996fc4d22e4685],
      "WillPaginate::PageNumber#==" => %w[afb0a9447138c641420468e343b23123b019da0e9d722b4a4b11eb0ea36a8e73]
    }.freeze #: Hash[String, Array[String]]

    # The methods of Ruby's that the reviewed bodies end with, each with the
    # classes of what they are called on: a class below one may answer with
    # something else. "File." is the class itself. And the bodies of them that
    # a person read, which give true or false too, or for `send` what the
    # method gives. RubyGems holds a copy of Resolv under Gem, which its own
    # installer loads.
    LEANED = {
      "empty?" => %w[String Array], "match?" => %w[Regexp], "all?" => %w[Array Set], "any?" => %w[Array Set], "include?" => %w[Array], "reduce" => %w[Array], "zero?" => %w[Integer], "exist?" => %w[File.],
      "first" => %w[Array], "==" => %w[Module], "send" => %w[BasicObject], "public_send" => %w[BasicObject], "__send__" => %w[BasicObject]
    }.freeze #: Hash[String, Array[String]]
    KNOWN = %w[
      ActiveModel::Validations::AcceptanceValidator::LazilyDefineAttributes#== ActiveSupport::ArrayInquirer#any? Concurrent::Agent#send FactoryBot::Decorator#send Minitest::Mock#__send__ Minitest::Mock#public_send Minitest::Mock#send
      Gem::Resolv::DNS::Requester::ConnectedUDP::Sender#send Gem::Resolv::DNS::Requester::TCP::Sender#send Gem::Resolv::DNS::Requester::UnconnectedUDP::Sender#send
      REXML::Functions.send Resolv::DNS::Requester::ConnectedUDP::Sender#send Resolv::DNS::Requester::TCP::Sender#send Resolv::DNS::Requester::UnconnectedUDP::Sender#send
    ].freeze #: Array[String]
    # The calls that a body of REVIEWED ends with only where what it handed the
    # name on to gave an object: a matcher, a template, or a list of them.
    ENDS_OF_OBJECTS = {
      "RSpec::Matchers::AliasedMatcher#method_missing" => %w[new],
      "RSpec::Rails::ViewRendering::EmptyTemplateResolver::ResolverDecorator#method_missing" => %w[first nullify_templates]
    }.freeze #: Hash[String, Array[String]]
    # The bodies whose last `==` is asked of a class for sure, since what
    # stands before it raises for any other object.
    OF_A_CLASS = %w[Zip::FileSystem::File::Stat#kind_of?].freeze #: Array[String]
    SENDS = %w[__send__ public_send send].freeze #: Array[String]

    # Libraries whose objects answer with something else, and that hand them
    # out in ways a text shows. The app's texts say whether one can be a
    # value there (EveryValue).
    APART = {
      "XPath" => /\AXPath::/,
      "Vips" => /\AVips::Image\b/,
      # `blank?` of a transaction gives the state it ended in, or nil.
      "ActiveRecord::Transaction" => /\AActiveRecord::Transaction\b/,
      # What `allow_any_instance_of(...).to receive(...)` gives.
      "RSpec::Mocks" => /\ARSpec::Mocks::AnyInstance::FluentInterfaceProxy\b/,
      # `be == 3` gives a matcher.
      "RSpec::Be" => /\ARSpec::Matchers::BuiltIn::Be\b/,

      # `is_a?` of an object that YARD has not resolved gives what Module#<=
      # gives, which may be nil.
      # `send` of a Ractor hands it a message, so what a proxy of one gives is
      # the Ractor.
      "Ractor" => /\ARactor\b/,
      # `==` of Bundler's graph gives the graph's vertices.
      "Molinillo" => /\A(?:Gem|Bundler|PubGrub)::(?:\w+::)*Molinillo\b|\AMolinillo\b/,
      # `eql?` of its empty range asks `empty?` of the other object.
      "PubGrub" => /\A(?:Bundler::)?PubGrub::/,
      # `===` of what stands for a matcher of RSpec gives what that one gives.
      "WebMock" => /\AWebMock::Util::ValuesStringifier::NestedRSpecMatcher\b/,
      # `present?` of a word of a grammar makes another word.
      "Parslet" => /\AParslet::(?:Accelerator|Atoms)::/,
      "YARD" => /\AYARD::CodeObjects::Proxy\b/,
      "Jbuilder" => /\AJbuilder/,
      "Builder" => /\A(?:Builder::|BlankSlate\z)/,
      "FactoryBot" => /\AFactoryBot::(?:DefinitionProxy|NullObject|Decorator)\b/,
      # `present?` of what it finds the server and the job runner by, which
      # it keeps in ScoutApm::Environment, gives `defined?`.
      "ScoutApm" => /\AScoutApm::\w+Integrations::/
    }.freeze #: Hash[String, Regexp]

    # A body the reader does not follow.
    class Unread < StandardError
    end

    # What one name gives: "bool", "bool?" (a bool or nil), or nil where a
    # body is held, with the place of it, and the libraries of APART whose
    # bodies are left out of it. leans are the methods with other names that a
    # body ends with, as `blank?` of a String does with `empty?`, and bare the
    # last names of the classes that answer the name by method_missing alone.
    Answer = Data.define(
      :gives, #: String?
      :held, #: String?
      :apart, #: Array[String]
      :leans, #: Array[String]
      :bare #: Array[String]
    )

    # A body in a file that the process has not loaded: its key and place,
    # whether it is a method_missing, and what it gives for each name it may
    # answer: the fields of a Read, "unread", or nil for one that takes no
    # plain call. above is the superclass as written, for a method_missing of
    # a class that has Ruby's own methods by its own text.
    Later = Data.define(
      :key, #: String
      :place, #: [String, Integer]
      :missing, #: bool
      :above, #: String?
      :reads #: Hash[String, untyped]
    )

    # The same body as its text shows it: its def, or nil where the text shows
    # none. hands is the name whose bodies answer in its place, for a
    # `delegate` line or an alias of another of the names.
    Written = Data.define(
      :key, #: String
      :place, #: [String, Integer]
      :node, #: Prism::DefNode?
      :result, #: Prism::ParseResult
      :missing, #: bool
      :above, #: String?
      :hands #: String?
    )

    # What a body gives by itself (:bool, :nil), and the names it asks of
    # another object, whose bodies are all read too. truths are the ones of
    # which only a true value is given on, as by `klass == Time || super`, and
    # leans the methods with other names that it ends with (LEANED).
    Read = Data.define(
      :kinds, #: Set[Symbol]
      :asks, #: Set[String]
      :truths, #: Set[String]
      :leans #: Set[String]
    )

    # @rbs @cache: LibraryCache
    # @rbs @modules: Array[Module]
    # @rbs @files: Array[String]
    # @rbs @later: Hash[String, Array[Later]]?
    # @rbs @shown: ^(String) -> String
    # @rbs @columns: Hash[String, String]
    # @rbs @texts: Hash[String, Prism::ParseResult]
    # @rbs @bare: Hash[String, Set[String]]
    # @rbs @leaning: Hash[String, String?]
    # @rbs @prepended: Hash[Module, bool]
    # @rbs @own: ^(String) -> bool
    # @rbs @questions: Hash[Symbol, UnboundMethod]
    # @rbs @reads: Hash[[String, Integer, String], Read]

    # Every class and module of the process. shown gives a path as the facts
    # may hold it. columns are the attributes of the models, each with one
    # that has it: Active Record writes `present?` for a column named present
    # at its first use. files are the Ruby files of the libraries that the
    # process has not loaded and may load later. own says whether a file is
    # the app's.
    # @rbs modules: Array[Module]
    # @rbs columns: Hash[String, String]
    # @rbs &shown: (String) -> String
    # @rbs files: Array[String]
    # @rbs own: (^(String) -> bool)?
    # @rbs cache: LibraryCache
    #: (Array[Module], ?columns: Hash[String, String], ?files: Array[String], ?own: (^(String) -> bool)?, ?cache: LibraryCache) { (String) -> String } -> void
    def initialize(modules, columns: {}, files: [], own: nil, cache: LibraryCache.new, &shown)
      @cache = cache
      @modules = modules
      @columns = columns
      @files = files
      @later = nil
      @shown = shown
      @texts = {} #: Hash[String, Prism::ParseResult]
      @reads = {} #: Hash[[String, Integer, String], Read]
      @bare = {} #: Hash[String, Set[String]]
      @leaning = {} #: Hash[String, String?]
      @prepended = {} #: Hash[Module, bool]
      @prepended.compare_by_identity
      @questions = {} #: Hash[Symbol, UnboundMethod]
      @own = own || ->(_) { false }
    end

    # The names as a text writes them, and the forms by which a file may give
    # a value another body of one. Nearly every file calls some of them.
    WRITTEN = NAMES.keys.map { Regexp.escape(_1) }.join("|") #: String
    CHANGES = /\bdef\s+(?:[\w:]+\s*\.\s*)?(?:#{WRITTEN})|\balias\s+:?(?:#{WRITTEN})|:["']?(?:#{WRITTEN})|["'](?:#{WRITTEN})["']|\bBasicObject\b|\bundef(?:_method)?\b|\bremove_method\b|\bmethod_missing\b/n #: Regexp
    # The calls that make a method by a name they are handed, and the ones
    # that make none: def_callback names the ways of a walk (RuboCop).
    MAKERS = /\A(?:define_|def_(?:instance_)?delegator|(?:instance_)?delegate|attr)/ #: Regexp
    KEEPERS = %i[def_callback method_defined? module_function private protected public public_method_defined? remove_method respond_to? undef_method].freeze #: Array[Symbol]

    # What each name gives. A name that another one asks is held with it.
    #: () -> Hash[String, Answer]
    def answers
      read = NAMES.keys.to_h { [_1, of(_1)] }
      NAMES.keys.to_h do |name|
        whole = [name] # What is asked for its every value.
        whole.each { |each| whole.concat(read.fetch(each)[0].asks.to_a - whole) }
        reached = whole.dup
        reached.each { |each| reached.concat((read.fetch(each)[0].asks | read.fetch(each)[0].truths).to_a - reached) }
        leans = reached.flat_map { read.fetch(_1)[0].leans.to_a }.uniq.sort
        held = reached.filter_map { read.fetch(_1)[1] }.first || leans.filter_map { leaning(_1) }.first #: String?
        kinds = whole.map { read.fetch(_1)[0].kinds }.reduce(:|) || Set[]
        kinds |= Set[:bool] if reached.size > whole.size
        apart = reached.flat_map { read.fetch(_1)[2] }
        apart |= ["Ractor"] if leans.intersect?(SENDS)
        gives = kinds.include?(:nil) ? "bool?" : "bool" unless held || kinds.empty?
        [name, Answer.new(gives: gives, held: held, apart: apart.uniq.sort, leans: leans, bare: reached.flat_map { bare_names(_1).to_a }.uniq.sort)]
      end
    end

    # @rbs kinds: Set[Symbol]
    # @rbs asks: Set[String]
    # @rbs truths: Set[String]
    # @rbs leans: Set[String]
    #: (?kinds: Set[Symbol], ?asks: Set[String], ?truths: Set[String], ?leans: Set[String]) -> Read
    def self.given(kinds: Set[], asks: Set[], truths: Set[], leans: Set[]) = Read.new(kinds: kinds, asks: asks, truths: truths, leans: leans)

    # What the body of a method gives. name is the name it answers, and
    # missing says that it is a method_missing asked for it.
    # @rbs node: Prism::DefNode
    # @rbs name: String
    # @rbs missing: bool
    #: (Prism::DefNode, String, ?missing: bool) -> Read
    def self.read(node, name, missing: false) = Body.new(node, name, missing).read

    private

    # The bodies of one name, joined, with the first place that is held and
    # the libraries that were left out.
    # @rbs name: String
    #: (String) -> [Read, String?, Array[String]]
    def of(name)
      kinds = Set.new #: Set[Symbol]
      asks = Set.new #: Set[String]
      truths = Set.new #: Set[String]
      leans = Set.new #: Set[String]
      apart = Set.new #: Set[String]
      column = @columns[name.delete_suffix("?")] if name.end_with?("?")
      held = "the column #{name.delete_suffix("?")} of #{column}" if column
      bodies(name).each do |mod, method, missing|
        library = APART.find { |_, pattern| named(method.owner)&.match?(pattern) }&.first
        next apart << library if library

        found = body(method, name, missing) or next
        kinds.merge(found.kinds)
        asks.merge(found.asks)
        truths.merge(found.truths)
        leans.merge(found.leans)
      rescue Unread
        held ||= "#{named(method.owner) || named(mod) || "a class with no name"}##{method.name}#{place(method)}"
      end
      later.fetch(name, []).each do |each|
        library = APART.find { |_, pattern| each.key.match?(pattern) }&.first
        next apart << library if library

        found = later_body(each, name) or next
        kinds.merge(found.kinds)
        asks.merge(found.asks)
        truths.merge(found.truths)
        leans.merge(found.leans)
      rescue Unread
        held ||= "#{each.key} (#{@shown.call(each.place[0])}:#{each.place[1]})"
      end
      [EveryAnswer.given(kinds: kinds, asks: asks, truths: truths, leans: leans), held, apart.to_a]
    end

    # What a body of a file that is not loaded gives, nil for one that takes
    # no plain call.
    # @rbs body: Later
    # @rbs name: String
    #: (Later, String) -> Read?
    def later_body(body, name)
      read = body.reads.fetch(name) or return
      raise Unread if read == "unread"

      EveryAnswer.given(kinds: read.fetch("kinds").to_set(&:to_sym), asks: read.fetch("asks").to_set, truths: read.fetch("truths").to_set, leans: read.fetch("leans").to_set)
    end

    # The same from its text.
    # @rbs body: Written
    # @rbs name: String
    #: (Written, String) -> Read?
    def written_later(body, name)
      node = body.node
      hands = body.hands if node.nil?
      return EveryAnswer.given(kinds: Set[], asks: Set[hands]) if hands
      return EveryAnswer.given(kinds: Set[:bool], asks: Set[]) if node.nil? && COMPILED.include?(body.key)
      return EveryAnswer.given(kinds: Set[:bool, :nil], asks: Set[]) if node.nil? && COMPILED_OR_NIL.include?(body.key)
      raise Unread if node.nil?
      return if !body.missing && !takes?(node, NAMES.fetch(name))
      return by_hand(body.key, node, name, body.missing) if REVIEWED.fetch(body.key, []).include?(digest(node, body.result))

      EveryAnswer.read(node, name, missing: body.missing)
    end

    # What a body of REVIEWED gives.
    # @rbs key: String
    # @rbs node: Prism::DefNode
    # @rbs name: String
    # @rbs missing: bool
    #: (String, Prism::DefNode, String, bool) -> Read
    def by_hand(key, node, name, missing)
      read = Body.new(node, name, missing).reviewed(asked(name), OF_A_CLASS.include?(key))
      read.with(leans: read.leans - ENDS_OF_OBJECTS.fetch(key, []))
    end

    # Whether a def takes a call with so many arguments and no block.
    # @rbs node: Prism::DefNode
    # @rbs count: Integer
    #: (Prism::DefNode, Integer) -> bool
    def takes?(node, count)
      given = node.parameters or return count.zero?
      return true if given.keywords.any?

      least = given.requireds.size + given.posts.size
      count >= least && (!given.rest.nil? || count <= least + given.optionals.size)
    end

    # The bodies of each name in the files that are not loaded. A class below
    # one without Ruby's own methods, whose text may stand in another file,
    # answers the names by its method_missing too.
    #
    # What a file gives hangs on its text alone, but for whose `delegate` the
    # process has, so a text of the last boot is not parsed again.
    #: () -> Hash[String, Array[Later]]
    def later
      @later ||= begin
        found = {} #: Hash[String, Array[Later]]
        reader = LibraryCache.key(__FILE__)
        %w[tree_digest.rb tree_digest_form.json].each { LibraryCache.add(reader, File.binread(File.join(__dir__.to_s, _1))) }
        LibraryCache.add(reader, delegates?.to_s)
        key = reader.hexdigest
        kept = @cache.read("every_answer", key) || {} #: Hash[String, Array[Array[untyped]]]
        now = {} #: Hash[String, Array[Array[untyped]]]
        @files.each do |file|
          text = File.binread(file)
          digest = Digest::SHA256.hexdigest(text)
          rows = now[digest] ||= kept[digest] || (text.match?(CHANGES) ? rows(text, file) : [])
          rows.each { |name, key_of, line, missing, above, reads| (found[name] ||= []) << Later.new(key: key_of, place: [file, line], missing: missing, above: above, reads: reads) }
        rescue SystemCallError
          next
        end
        @cache.write("every_answer", key, now) unless now == kept
        unsettled = found.delete("") || []
        NAMES.each_key do |name|
          below = unsettled
          without = bare_names(name).merge(found.fetch(name, []).select(&:missing).map { last(_1.key.delete_suffix("##{MISSING}")) })
          loop do
            more = below.select { _1.above && without.include?(last(_1.above)) }
            break if more.empty?

            below -= more
            more.each do |each|
              (found[name] ||= []) << each
              without << last(each.key.delete_suffix("##{MISSING}"))
            end
          end
        end
        found
      end
    end

    # The bodies that a text gives, as the cache keeps them: the name, the
    # fields of Later, and what the body gives for each name it may answer.
    # @rbs text: String
    # @rbs file: String
    #: (String, String) -> Array[Array[untyped]]
    def rows(text, file)
      found = [] #: Array[Array[untyped]]
      result = Prism.parse(text)
      gather(result.value, "", file, result) do |name, body|
        reads = (name.empty? ? NAMES.keys : [name]).to_h do |each|
          read = written_later(body, each)
          [each, read && { "kinds" => read.kinds.map(&:to_s), "asks" => read.asks.to_a, "truths" => read.truths.to_a, "leans" => read.leans.to_a }]
        rescue Unread
          [each, "unread"]
        end
        found << [name, body.key, body.place[1], body.missing, body.above, reads]
      end
      found
    end

    # The last names of the classes that do not have the method, so a class
    # below one answers the name by its method_missing. The ones of the files
    # that are not loaded are added as those are read.
    # @rbs name: String
    #: (String) -> Set[String]
    def bare_names(name)
      @bare[name] ||= @modules.select { Class === _1 && !ask(_1, :public_method_defined?, name) && !ask(_1, :singleton_class?) }.filter_map { named(_1) }.to_set { last(_1) }
    end

    # The last part of a constant's name.
    # @rbs name: String
    #: (String) -> String
    def last(name) = name[/\w*\z/].to_s

    # Gives each body with its name, and under the name "" a method_missing
    # of a class whose superclass may be one without Ruby's own methods.
    # @rbs node: Prism::Node
    # @rbs owner: String
    # @rbs file: String
    # @rbs result: Prism::ParseResult
    # @rbs &give: (String, Written) -> void
    # @rbs inside: bool
    #: (Prism::Node, String, String, Prism::ParseResult, ?inside: bool) { (String, Written) -> void } -> void
    def gather(node, owner, file, result, inside: false, &give)
      place = [file, node.location.start_line] #: [String, Integer]
      case node
      when Prism::ClassNode, Prism::ModuleNode
        owner = [owner, node.constant_path.slice].reject(&:empty?).join("::")
        above = node.is_a?(Prism::ClassNode) ? node.superclass&.slice : nil
        bare(node).each { |name, missing| give.call(name, Written.new(key: "#{owner}##{MISSING}", place: place, node: missing, result: result, missing: true, above: above, hands: nil)) }
      when Prism::DefNode
        give.call(node.name.to_s, Written.new(key: "#{owner}##{node.name}", place: place, node: node, result: result, missing: false, above: nil, hands: nil)) if NAMES.key?(node.name.to_s)
      when Prism::AliasMethodNode
        aliased(node.new_name, node.old_name, owner, place, result, &give)
      when Prism::CallNode
        made(node, owner, place, result, inside, &give)
      end
      inside ||= node.is_a?(Prism::DefNode)
      node.compact_child_nodes.each { gather(_1, owner, file, result, inside: inside, &give) }
    end

    # The bodies that a call makes by a name written in it: an alias of a def
    # of the same text, a `delegate`, else one that the text does not show.
    # Outside a def any call with no receiver may make one, since a library
    # has macros of its own.
    # @rbs node: Prism::CallNode
    # @rbs owner: String
    # @rbs place: [String, Integer]
    # @rbs result: Prism::ParseResult
    # @rbs inside: bool
    # @rbs &give: (String, Written) -> void
    #: (Prism::CallNode, String, [String, Integer], Prism::ParseResult, bool) { (String, Written) -> void } -> void
    def made(node, owner, place, result, inside, &give)
      given = node.arguments&.arguments || []
      listed(node).each { |name| give.call(name, Written.new(key: "#{owner}##{name}", place: place, node: nil, result: result, missing: false, above: nil, hands: nil)) }
      return aliased(given.first, given[1], owner, place, result, &give) if node.name == :alias_method
      return unless node.name.to_s.match?(MAKERS) || (!inside && node.receiver.nil? && !KEEPERS.include?(node.name))

      given.each do |each|
        name = spelled(each)
        next aliased(each, nil, owner, place, result, &give) unless name && delegate?(node, name)

        give.call(name, Written.new(key: "#{owner}##{name}", place: place, node: nil, result: result, missing: false, above: nil, hands: name))
      end
    end

    # The names that a loop over a list written in place hands to what makes a
    # method, as `[:==, :<].each { |name| define_method(name) { ... } }`.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> Array[String]
    def listed(call)
      list = call.receiver
      block = call.block
      return [] unless list.is_a?(Prism::ArrayNode) && block.is_a?(Prism::BlockNode)

      names = list.elements.filter_map { spelled(_1) }.select { NAMES.key?(_1) }
      return [] if names.empty?

      nodes = [block] #: Array[Prism::Node]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      nodes.any? { |each| each.is_a?(Prism::CallNode) && each.name.to_s.match?(MAKERS) && (each.arguments&.arguments || []).any? { spelled(_1).nil? } } ? names : []
    end

    # @rbs made: Prism::Node?
    # @rbs from: Prism::Node?
    # @rbs owner: String
    # @rbs place: [String, Integer]
    # @rbs result: Prism::ParseResult
    # @rbs &give: (String, Written) -> void
    #: (Prism::Node?, Prism::Node?, String, [String, Integer], Prism::ParseResult) { (String, Written) -> void } -> void
    def aliased(made, from, owner, place, result, &give)
      name = spelled(made)
      return unless name && NAMES.key?(name)

      old = spelled(from)
      nodes = [result.value] #: Array[Prism::Node]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      old = first_name(nodes, old)
      hands = old if old && old != name && NAMES.fetch(old, -1) == NAMES.fetch(name)
      defs = nodes.select { |each| each.is_a?(Prism::DefNode) && each.name.to_s == old }
      node = defs.first
      give.call(name, Written.new(key: "#{owner}##{old || name}", place: place, node: defs.one? && node.is_a?(Prism::DefNode) ? node : nil, result: result, missing: false, above: nil, hands: hands))
    end

    # The name that a chain of aliases in a text starts from.
    # @rbs nodes: Array[Prism::Node]
    # @rbs name: String?
    #: (Array[Prism::Node], String?) -> String?
    def first_name(nodes, name)
      aliases = nodes.filter_map do |node|
        case node
        when Prism::AliasMethodNode then [spelled(node.new_name), spelled(node.old_name)]
        when Prism::CallNode then node.arguments&.arguments&.first(2)&.map { spelled(_1) } if node.name == :alias_method
        end
      end.uniq
      seen = [name]
      while (above = aliases.select { _1.first == name }).one? && !seen.include?(above.fetch(0)[1])
        seen << (name = above.fetch(0)[1])
      end
      name
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> String?
    def spelled(node) = node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode) ? node.unescaped : nil

    # The names that a class answers by method_missing, since its text takes
    # Ruby's own methods away, each with its method_missing where the text
    # shows one: with none, the call raises or runs the one of a class or a
    # module above, which is read where it stands. "" is given for a
    # method_missing alone.
    # @rbs node: Prism::ClassNode | Prism::ModuleNode
    #: (Prism::ClassNode | Prism::ModuleNode) -> Array[[String, Prism::DefNode?]]
    def bare(node)
      inside = [node.body].compact #: Array[Prism::Node]
      inside.each { |each| inside.concat(each.compact_child_nodes) unless each.is_a?(Prism::ClassNode) || each.is_a?(Prism::ModuleNode) || each.is_a?(Prism::DefNode) || others?(each) }
      missing = inside.find { |each| each.is_a?(Prism::DefNode) && each.name.to_s == MISSING }
      missing = nil unless missing.is_a?(Prism::DefNode)
      above = node.is_a?(Prism::ClassNode) ? node.superclass&.slice.to_s.delete_prefix("::") : nil
      # Ruby gives BasicObject itself these four.
      names = above == "BasicObject" && node.constant_path.slice != "Object" ? NAMES.keys - %w[! != equal? ==] : [] #: Array[String]
      mixed = false
      inside.each do |each|
        case each
        when Prism::UndefNode then names |= each.names.flat_map { |given| (name = spelled(given)) ? [name] : NAMES.keys }
        when Prism::CallNode
          mixed ||= each.name == :include && each.receiver.nil? && (each.arguments&.arguments || []).any? { !_1.slice.match?(/\A(?:::)?Kernel\z/) }
          next unless each.name == :undef_method && each.receiver.nil?

          names |= (each.arguments&.arguments || []).flat_map { |given| (name = spelled(given)) ? [name] : NAMES.keys }
        end
      end
      names &= NAMES.keys
      return missing ? [["", missing]] : [] if names.empty?
      return [] if missing.nil? && !mixed

      names.map { |name| [name, missing] }
    end

    # Whether the node runs a block for each symbol of a list written there,
    # and the list holds none of the names, as `[:gem].each { undef_method _1 }`.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def others?(node)
      return false unless node.is_a?(Prism::CallNode) && node.name == :each && (list = node.receiver).is_a?(Prism::ArrayNode)

      list.elements.all? { |each| (name = spelled(each)) && !NAMES.key?(name) }
    end

    # The definitions of a method that stand in the module itself. One that is
    # prepended to it hides the module's own, and calls it by super.
    # @rbs mod: Module
    # @rbs method: UnboundMethod?
    #: (Module, UnboundMethod?) -> Array[UnboundMethod]
    def own(mod, method)
      return [] unless method
      return [method].select { ask(_1.owner, :equal?, mod) } unless prepended?(mod)

      found = [] #: Array[UnboundMethod]
      chain = [method] #: Array[UnboundMethod]
      chain.each do |each|
        found << each if ask(each.owner, :equal?, mod)
        above = each.super_method
        chain << above if above
      end
      found
    end

    # Whether a module stands in front of the module itself. Each is asked
    # once and not once a name, since the list of ancestors is long.
    # @rbs mod: Module
    #: (Module) -> bool
    def prepended?(mod)
      @prepended.fetch(mod) { @prepended[mod] = !ask(ask(mod, :ancestors).first, :equal?, mod) }
    end

    # The place of a body, other than Ruby's own, that may run where a body
    # ends with a call of the name, nil for none. For a name of LEANED every
    # class below the ones named there counts, and for any other name, which
    # a library calls on what it made itself, the bodies that the app wrote.
    # @rbs name: String
    #: (String) -> String?
    def leaning(name)
      return @leaning[name] if @leaning.key?(name)

      owners = LEANED[name]&.filter_map { |owner| owner.end_with?(".") ? Object.const_get(owner.delete_suffix(".")).singleton_class : Object.const_get(owner) } #: Array[Module]?
      place = nil #: String?
      @modules.each do |mod|
        next if owners&.none? { ask(mod, :<=, _1) }

        own(mod, method_of(mod, name)).each do |method|
          path = method.source_location&.first
          next if path.nil? || path.start_with?("<internal:") || (owners ? KNOWN.include?("#{called(method.owner)}#{name}".delete_prefix("Gem::")) : !@own.call(path))

          place ||= "#{named(method.owner) || "a class with no name"}##{name}#{place(method)}"
        end
      end
      @leaning[name] = place
    end

    # Each method that may run for a call of the name, with the class or the
    # module it was found on, and whether it is a method_missing. A
    # method_missing hands on to the next one above by super.
    # @rbs name: String
    #: (String) -> Array[[Module, UnboundMethod, bool]]
    def bodies(name)
      found = [] #: Array[[Module, UnboundMethod, bool]]
      seen = Set.new #: Set[untyped]
      @modules.each do |mod|
        method = method_of(mod, name)
        own(mod, method).each { found << [mod, _1, false] }
        next if !(Class === mod) || (method && ask(mod, :public_method_defined?, name))

        chain = [method_of(mod, MISSING)].compact
        chain.each do |missing|
          found << [mod, missing, true] if seen.add?([missing.owner.object_id, missing.source_location])
          above = missing.super_method
          chain << above if above
        end
      end
      found
    end

    # What a method gives, nil for one that gives nothing, since it raises
    # or takes no such call.
    # @rbs method: UnboundMethod
    # @rbs name: String
    # @rbs missing: bool
    #: (UnboundMethod, String, bool) -> Read?
    def body(method, name, missing)
      # A call with another number of arguments raises, or runs a method that
      # only bears the name: EveryValue asks the texts for one.
      count = NAMES.fetch(name)
      return if !missing && (method.arity.negative? ? count < -method.arity - 1 : count != method.arity)

      path, line = method.source_location
      # Ruby writes some of its own methods in Ruby, by its version.
      path = nil if path&.start_with?("<internal:")
      key = "#{named(method.owner)}##{method.original_name}"
      return if key.match?(RAISING) && path.nil?

      return EveryAnswer.given(kinds: Set[:bool], asks: Set[]) if path.nil? && (COMPILED.include?(key) || copied?(method))
      return EveryAnswer.given(kinds: Set[:bool, :nil], asks: Set[]) if path.nil? && COMPILED_OR_NIL.include?(key)
      raise Unread if path.nil? || line.nil?
      return EveryAnswer.given(kinds: Set[], asks: Set[name]) if made?(key, path, method.owner)

      # Ruby's Delegator, and each class that DelegateClass makes, sends the
      # call to the object it holds.
      return EveryAnswer.given(kinds: Set[], asks: Set[name]) if delegator?(path)

      @reads[[path, line, name]] ||= written(path, line, method.original_name.to_s, key, name, missing, method.owner)
    end

    # What a reviewed body may ask: the same name of what it holds, and the
    # bodies of `==` and `eql?` ask one another.
    # @rbs name: String
    #: (String) -> Set[String]
    def asked(name) = EQUALITIES.include?(name) ? EQUALITIES : Set[name]

    # Whether the method is one of MADE, by the file that it names or by the
    # one that opens its class.
    # @rbs key: String
    # @rbs path: String
    # @rbs owner: Module
    #: (String, String, Module) -> bool
    def made?(key, path, owner)
      digests = MADE.fetch(key, nil) or return false
      opened = Object.const_source_location(named(owner).to_s)&.first #: String?
      [path, opened].compact.any? { |file| File.file?(file) && digests.include?(Digest::SHA256.file(file).hexdigest) }
    end

    # @rbs path: String
    # @rbs line: Integer
    # @rbs original: String
    # @rbs key: String
    # @rbs name: String
    # @rbs missing: bool
    # @rbs owner: Module
    #: (String, Integer, String, String, String, bool, Module) -> Read
    def written(path, line, original, key, name, missing, owner)
      result = @texts[path] ||= Prism.parse_file(path)
      nodes = [result.value] #: Array[Prism::Node]
      found = [] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        found << node if node.location.start_line == line && ((node.is_a?(Prism::DefNode) && node.name.to_s == original) || delegate?(node, original) || proxy?(node, owner) || forwards?(node))
      end
      raise Unread unless result.success? && found.size == 1

      node = found.fetch(0)
      return EveryAnswer.given(kinds: Set[], asks: Set[name]) unless node.is_a?(Prism::DefNode)
      return by_hand(key, node, name, missing) if REVIEWED.fetch(key, []).include?(digest(node, result))

      EveryAnswer.read(node, name, missing: missing)
    rescue SystemCallError
      raise Unread
    end

    # A `delegate` line of Active Support's that gives the method of the same
    # name of another object, and nothing where that object is nil.
    # @rbs node: Prism::Node
    # @rbs name: String
    #: (Prism::Node, String) -> bool
    def delegate?(node, name)
      return false unless node.is_a?(Prism::CallNode) && node.name == :delegate && node.receiver.nil? && NAMES.key?(name)
      return false unless delegates?

      *names, options = node.arguments&.arguments || []
      names.any? { _1.is_a?(Prism::SymbolNode) && _1.unescaped == name } && options.is_a?(Prism::KeywordHashNode) &&
        options.elements.all? { |pair| pair.is_a?(Prism::AssocNode) && (key = pair.key).is_a?(Prism::SymbolNode) && key.unescaped == "to" }
    end

    # Whether `delegate` is Active Support's in this process.
    #: () -> bool
    def delegates?
      ask(Module, :instance_method, :delegate).source_location&.first.to_s.end_with?("/active_support/core_ext/module/delegation.rb")
    rescue NameError
      false
    end

    # Whether a call makes methods by a name in hand that each call the one of
    # the same name on another object, as
    # `define_method(name) { |*a, &b| @proc.__send__(name, *a, &b) }`.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def forwards?(node)
      return false unless node.is_a?(Prism::CallNode) && node.name == :define_method && (block = node.block).is_a?(Prism::BlockNode) && (body = block.body).is_a?(Prism::StatementsNode)

      call = body.body.first
      made = node.arguments&.arguments&.first
      return false unless body.body.one? && call.is_a?(Prism::CallNode) && call.receiver && Body::SENDS.include?(call.name) && made.is_a?(Prism::LocalVariableReadNode)

      given = call.arguments&.arguments&.first
      given.is_a?(Prism::LocalVariableReadNode) && given.name == made.name && given.depth == made.depth + 1
    end

    # Whether the call made the class, as Active Support's own DelegateClass
    # does with a method for each of the class it is handed, which calls the
    # method of the same name on the object that it holds.
    # @rbs node: Prism::Node
    # @rbs owner: Module
    #: (Prism::Node, Module) -> bool
    def proxy?(node, owner)
      return false unless node.is_a?(Prism::CallNode) && node.name == :DelegateClass && Class === owner

      above = ask(owner, :ancestors)[1] #: Module?
      !above.nil? && named(above) == "ActiveSupport::Delegation::ClassDelegator"
    end

    # @rbs node: Prism::DefNode
    # @rbs result: Prism::ParseResult
    #: (Prism::DefNode, Prism::ParseResult) -> String?
    def digest(node, result)
      TreeDigest.of(node, result.source.source.encoding)
    rescue TreeDigest::Unknown
      nil
    end

    # Whether the method is Kernel's, in the copy of it with no name that
    # Delegator holds.
    # @rbs method: UnboundMethod
    #: (UnboundMethod) -> bool
    def copied?(method)
      return false unless defined?(::Delegator)

      named(method.owner).nil? && ask(::Delegator, :ancestors).any? { ask(_1, :equal?, method.owner) } && COMPILED.include?("Kernel##{method.original_name}")
    end

    # @rbs path: String
    #: (String) -> bool
    def delegator?(path) = File.basename(path) == "delegate.rb" && [RbConfig::CONFIG["rubylibdir"], *Gem.loaded_specs["delegate"]&.full_require_paths].include?(File.dirname(path))

    # @rbs mod: Module
    # @rbs question: Symbol
    # @rbs *given: untyped
    #: (Module, :name) -> String?
    #: (Module, :ancestors) -> Array[Module]
    #: (Module, :singleton_class?) -> bool
    #: (Module, Symbol, *untyped) -> untyped
    def ask(mod, question, *given) = (@questions[question] ||= Module.instance_method(question)).bind_call(mod, *given)

    # @rbs mod: Module
    # @rbs name: String
    #: (Module, String) -> UnboundMethod?
    def method_of(mod, name)
      # Most modules have no such method, and an error costs far more than a
      # question.
      return unless ask(mod, :method_defined?, name) || ask(mod, :private_method_defined?, name)

      ask(mod, :instance_method, name)
    rescue NameError
      nil
    end

    # The name of a class with the mark before a method: `.` for a method of
    # the class itself.
    # @rbs mod: Module
    #: (Module) -> String
    def called(mod)
      name = named(mod)
      name ? "#{name}#" : "#{mod.inspect[/\A#<Class:([\w:]+)>\z/, 1]}."
    end

    # @rbs mod: Module
    #: (Module) -> String?
    def named(mod) = ask(mod, :name)

    # @rbs method: UnboundMethod
    #: (UnboundMethod) -> String
    def place(method)
      path, line = method.source_location
      path ? " (#{@shown.call(path)}:#{line})" : ""
    end

    # What the body of one def gives.
    class Body
      # @rbs @node: Prism::DefNode
      # @rbs @name: String
      # @rbs @missing: bool
      # @rbs @asks: Set[String]
      # @rbs @truths: Set[String]
      # @rbs @leans: Set[String]

      # The ways to call a method by a name in hand.
      SENDS = %i[__send__ send public_send].freeze #: Array[Symbol]

      # @rbs node: Prism::DefNode
      # @rbs name: String
      # @rbs missing: bool
      #: (Prism::DefNode, String, bool) -> void
      def initialize(node, name, missing)
        @node = node
        @name = name
        @missing = missing
        @asks = Set.new #: Set[String]
        @truths = Set.new #: Set[String]
        @leans = Set.new #: Set[String]
      end

      #: () -> Read
      def read
        kinds = value(@node.body)
        nodes = [@node.body].compact #: Array[Prism::Node]
        nodes.each do |each|
          # A block of the method may return for it.
          nodes.concat(each.compact_child_nodes) unless each.is_a?(Prism::DefNode) || each.is_a?(Prism::LambdaNode)
          next unless each.is_a?(Prism::ReturnNode)

          given = each.arguments&.arguments || []
          raise Unread if given.size > 1

          kinds |= value(given.first)
        end
        EveryAnswer.given(kinds: kinds, asks: @asks, truths: @truths, leans: @leans)
      end

      # What a body that a person read gives: true or false, by the methods
      # it ends with, which another class may answer in its own way. classes
      # says that its `==` is asked of a class.
      # @rbs asked: Set[String]
      # @rbs classes: bool
      #: (Set[String], bool) -> Read
      def reviewed(asked, classes)
        ends(@node.body, false)
        nodes = [@node.body].compact #: Array[Prism::Node]
        nodes.each do |each|
          nodes.concat(each.compact_child_nodes) unless each.is_a?(Prism::DefNode)
          each.arguments&.arguments&.each { ends(_1, false) } if each.is_a?(Prism::ReturnNode)
        end
        @leans << "==" if classes && @asks.delete?("==")
        EveryAnswer.given(kinds: Set[:bool], asks: @asks | asked, truths: @truths, leans: @leans)
      end

      private

      # Notes the methods that a body gives the values of. truth says that
      # only a true value is given on.
      # @rbs node: Prism::Node?
      # @rbs truth: bool
      #: (Prism::Node?, bool) -> void
      def ends(node, truth)
        case node
        when Prism::ParenthesesNode, Prism::BlockNode then ends(node.body, truth)
        when Prism::StatementsNode then ends(node.body.last, truth)
        when Prism::ElseNode, Prism::WhenNode then ends(node.statements, truth)
        when Prism::IfNode then [node.statements, node.subsequent].each { ends(_1, truth) }
        when Prism::UnlessNode, Prism::CaseNode then [*(node.is_a?(Prism::CaseNode) ? node.conditions : [node.statements]), node.else_clause].each { ends(_1, truth) }
        when Prism::BeginNode
          clauses = [node.rescue_clause].compact
          clauses.each { |clause| (after = clause.subsequent) && clauses << after }
          clauses.each { ends(_1.statements, truth) }
          ends(node.else_clause || node.statements, truth)
        when Prism::AndNode then [node.left, node.right].each { ends(_1, truth) }
        when Prism::OrNode
          ends(node.left, true)
          ends(node.right, truth)
        when Prism::LocalVariableReadNode then written(node.name, truth)
        when Prism::CallNode
          name = node.name.to_s
          if NAMES.fetch(name, -1) == (node.arguments&.arguments || []).size then (truth ? @truths : @asks) << name
          else @leans << name
          end
          ends(node.block, truth) if HANDING.include?(node.name)
        end
      end

      # The calls that give what their block does.
      HANDING = %i[synchronize with].freeze #: Array[Symbol]

      # @rbs name: Symbol
      # @rbs truth: bool
      #: (Symbol, bool) -> void
      def written(name, truth)
        nodes = [@node.body].compact #: Array[Prism::Node]
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          ends(node.value, truth) if node.is_a?(Prism::LocalVariableWriteNode) && node.name == name && !node.value.is_a?(Prism::LocalVariableReadNode)
        end
      end

      # What a node gives: true or false, nil, or nothing where it asks
      # another body or raises.
      # @rbs node: Prism::Node?
      #: (Prism::Node?) -> Set[Symbol]
      def value(node)
        # A nil pattern in a case can call the application's NilClass#==.
        return Set[:nil] unless node

        case node
        when Prism::NilNode then Set[:nil]
        when Prism::TrueNode, Prism::FalseNode then Set[:bool]
        when Prism::ParenthesesNode then value(node.body)
        when Prism::StatementsNode then value(node.body.last)
        when Prism::ElseNode then value(node.statements)
        when Prism::IfNode then value(node.statements) | value(node.subsequent)
        when Prism::UnlessNode then value(node.statements) | value(node.else_clause)
        when Prism::BeginNode then begun(node)
        when Prism::CaseNode then node.conditions.map { value(_1) }.reduce(value(node.else_clause), :|)
        when Prism::WhenNode then value(node.statements)
        when Prism::AndNode then failing(node.left) | value(node.right)
        when Prism::OrNode then truthy(node.left) | value(node.right)
        when Prism::ReturnNode then Set[]
        when Prism::SuperNode, Prism::ForwardingSuperNode then above
        when Prism::CallNode then called(node)
        else raise Unread
        end
      end

      # The end of the body or of its else, and of each rescue. What an
      # ensure gives is dropped.
      # @rbs node: Prism::BeginNode
      #: (Prism::BeginNode) -> Set[Symbol]
      def begun(node)
        clauses = [node.rescue_clause].compact
        clauses.each { |clause| (after = clause.subsequent) && clauses << after }
        clauses.map { value(_1.statements) }.reduce(value(node.else_clause || node.statements), :|)
      end

      # What the left of an `&&` gives where the right does not run: nil or
      # false, whatever it is.
      # @rbs node: Prism::Node
      #: (Prism::Node) -> Set[Symbol]
      def failing(node)
        asks = @asks.dup
        truths = @truths.dup
        leans = @leans.dup
        value(node)
      rescue Unread
        @asks = asks || @asks
        @truths = truths || @truths
        @leans = leans || @leans
        Set[:bool, :nil]
      end

      # What the left of an `||` gives where the right does not run.
      # @rbs node: Prism::Node
      #: (Prism::Node) -> Set[Symbol]
      def truthy(node)
        before = @asks
        @asks = Set.new
        given = value(node) - [:nil]
        @truths |= @asks
        @asks = before
        given
      end

      # The next body above: another definition of the name, or the next
      # method_missing, and each of those is read.
      #: () -> Set[Symbol]
      def above
        @asks << @name unless @missing
        Set[]
      end

      # @rbs node: Prism::CallNode
      #: (Prism::CallNode) -> Set[Symbol]
      def called(node)
        arguments = node.arguments&.arguments || []
        if node.receiver.nil? && node.name == :raise
          @leans << "raise"
          return Set[]
        end
        raise Unread if node.safe_navigation?
        if @missing && handed?(node, arguments)
          @leans << node.name.to_s
          return handed
        end
        raise Unread if node.block || arguments.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::KeywordHashNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }

        name = node.name.to_s
        raise Unread unless NAMES.fetch(name, -1) == arguments.size

        @asks << name
        Set[]
      end

      #: () -> Set[Symbol]
      def handed
        @asks << @name
        Set[]
      end

      # Whether a method_missing calls the method it was asked for on another
      # object: by its first parameter, which nothing in it writes, or by all
      # of its arguments (`...`).
      # @rbs node: Prism::CallNode
      # @rbs arguments: Array[Prism::Node]
      #: (Prism::CallNode, Array[Prism::Node]) -> bool
      def handed?(node, arguments)
        return false unless node.receiver && SENDS.include?(node.name)

        parameters = @node.parameters
        first = parameters&.requireds&.first
        given = arguments.first
        return given.is_a?(Prism::ForwardingArgumentsNode) if first.nil?
        return false unless first.is_a?(Prism::RequiredParameterNode) && given.is_a?(Prism::LocalVariableReadNode) && given.name == first.name

        !written?(first.name)
      end

      # @rbs name: Symbol
      #: (Symbol) -> bool
      def written?(name)
        nodes = [@node.body].compact #: Array[Prism::Node]
        nodes.any? do |node|
          nodes.concat(node.compact_child_nodes)
          case node
          when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableTargetNode then node.name == name
          else false
          end
        end
      end
    end
  end
end
