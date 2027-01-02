# frozen_string_literal: true

require "test_helper"
require "sigfactory/contracts"
require "sigfactory/workspace"

# A type that a contract gives a library's method is written where the
# app's answers say that the app holds the method the type was checked
# for, and nowhere else. The contract here is invented; the method is
# Rails's own, as the shop's facts report it.
class ContractTypesTest < Minitest::Test
  C = Sigfactory::Contracts
  F = Sigfactory::Facts

  OWNER = "AbstractController::Base"
  PATH = "lib/abstract_controller/base.rb"
  PREMISE = C::Premise.new(gem: "actionpack", path: PATH, key: "#{OWNER}#controller_path@0", bodies: %w[aa])
  MEMBER = C::Member.new(owner: OWNER, name: "controller_path", gem: "actionpack", path: PATH, shape: "()", type: "() -> ::String", defined_by: nil, statement: nil, reads: nil, reaches: nil, writers: [], generator: nil, expands: nil)
  PATHS = C::Contract.new(name: "actionpack/controller_paths", premises: [PREMISE], typed: [MEMBER], guards: [], assumed: [])

  FILE = "abstract_controller/base.rbs"
  UNTYPED = "  def controller_path: () ?{ (untyped) -> untyped } -> untyped\n"
  TYPED = "  def controller_path: () -> ::String\n"

  PROBE = <<~RUBY
    mailer = ReceiptMailer.new
    mailer.controller_path.fold
  RUBY
  REFUSED = ["app/probe.rb:2:23: [error] Type `::String` does not have method `fold`"].freeze

  # The shop's facts with the app's answers for the contract: by default
  # the ones under which it stands.
  def facts(body: {}, held: {}, base: Shop.facts)
    answer = { gem: "actionpack", version: "8.1.0", path: PATH, key: PREMISE.key, digest: "aa", state: "active", detail: nil }.merge(body)
    typed = { owner: OWNER, name: "controller_path", state: "defined", gem: "actionpack", path: PATH, defined_as: "def", defined_by: nil, reads: nil, ahead: [] }.merge(held)
    base.with(bodies: [F::Body.new(**answer)], typed_methods: [F::TypedMethod.new(**typed)])
  end

  def written(facts, contracts = [PATHS]) = Sigfactory::Signatures.of(facts, Shop.declarations, Shop.outlines, contracts)

  # The owner's file as it is with no contract.
  def plain = @plain ||= written(Shop.facts, []).fetch(FILE)

  # Why the method stays untyped, as `sigfactory untyped` prints it.
  def reasons(facts, contracts = [PATHS])
    Sigfactory::Signatures.untyped(facts, Shop.declarations, Shop.outlines, contracts).filter_map { |owner, entry| entry.reason if owner == OWNER && entry.subject == "method controller_path" }
  end

  # What the person can do about it, as `sigfactory untyped` prints it.
  def fixes(facts, contracts = [PATHS])
    Sigfactory::Signatures.untyped(facts, Shop.declarations, Shop.outlines, contracts).filter_map { |owner, entry| entry.fix if owner == OWNER && entry.subject == "method controller_path" }
  end

  def ahead(name, kind) = F::Ahead.new(name: name, kind: kind)

  # What the ledger says each call of a typed method stands on.
  def hypotheses(facts, *contracts) = Sigfactory::Signatures::Writer.new(facts, Shop.declarations, Shop.outlines, contracts).hypotheses

  def test_parameter_merge_only_takes_multiple_hashes_when_the_method_does
    member = C.shipped.flat_map(&:typed).find { _1.method_name == "ActionController::Parameters#merge" }
    one = [F::Parameter.new(kind: "req", name: "other_hash")]
    many = [F::Parameter.new(kind: "rest", name: "other_hashes"), F::Parameter.new(kind: "block", name: "block")]
    single = Sigfactory::Signatures.fitted(member, one)
    assert_equal "(untyped other_hash)", single.shape
    assert_equal "(untyped) ?{ (untyped, untyped, untyped) -> untyped } -> ::ActionController::Parameters", single.type
    plural = Sigfactory::Signatures.fitted(member.with(shape: "(*untyped other_hashes)"), many)
    assert_equal "(*untyped other_hashes)", plural.shape
    assert_equal "(*untyped) ?{ (untyped, untyped, untyped) -> untyped } -> ::ActionController::Parameters", plural.type
    assert_equal member.type, Sigfactory::Signatures.fitted(member.with(name: "other"), one).type
    assert_equal member.type, Sigfactory::Signatures.fitted(member, many).type
  end

  def test_the_reviewed_session_readers_alone_do_not_type_page
    contract = C.shipped.find { |item| item.typed.any? { _1.method_name == "Capybara::DSL#page" } } || flunk
    member = contract.typed.first
    page = F::Method.new(name: "page", singleton: false, visibility: "public", parameters: [])
    library = Shop.facts.outside.find { _1.namespace.kind == "module" } || flunk
    library = library.with(namespace: library.namespace.with(name: member.owner, defined_methods: [page], includes: [], extends: [], constants: []), app_methods: [])
    bodies = contract.premises.map do |item|
      F::Body.new(gem: item.gem, version: "3.40.0", path: item.path, key: item.key, digest: item.bodies.first, state: "active", detail: nil)
    end
    given = facts(held: { owner: member.owner, name: member.name, gem: member.gem, path: member.path })
    given = given.with(bodies: bodies, outside: given.outside + [library])
    assert C.standing([contract], bodies).first.stands?
    entries = Sigfactory::Signatures.untyped(given, Shop.declarations, Shop.outlines, [contract])
    assert entries.any? { |owner, entry| owner == member.owner && entry.subject == "method page" && entry.reason.include?("example group") }
    assert_includes written(facts).fetch(FILE), TYPED
  end

  # A library's helper_method writes a def that takes any arguments, so the
  # interface of a helper module would ask that of every view, and the
  # checker would refuse the views that answer with the contract's type. The
  # interface has that type too, unless a module of the app holds the name.
  def test_the_interface_of_a_helper_has_the_type_a_contract_gives_a_helper_method
    owner = "ActionMailer::Base::HelperMethods"
    rest = [F::Parameter.new(kind: "rest", name: "*"), F::Parameter.new(kind: "keyrest", name: "**")]
    title = F::Method.new(name: "site_title", singleton: false, visibility: "public", parameters: rest)
    library = Shop.facts.outside.find { _1.namespace.kind == "module" } || flunk
    library = library.with(namespace: library.namespace.with(name: owner, defined_methods: [title], includes: [], extends: [], constants: []), app_methods: [])
    base = Shop.facts.with(views: Shop.facts.views.map { _1.with(helper_methods: _1.helper_methods + [title]) }, outside: Shop.facts.outside + [library])
    contract = PATHS.with(typed: [MEMBER.with(owner:, name: "site_title", shape: "(*untyped, **untyped)")])
    line = lambda do |facts, contracts|
      written(facts, contracts).fetch("receipts_helper.rbs")[/^ *interface ::ReceiptsHelper::_View\n.*?^ *end/m].to_s[/def site_title: .*/]
    end
    standing = facts(held: { owner:, name: "site_title" }, base:)
    assert_equal "def site_title: () -> ::String", line.(standing, [contract])
    assert_equal "def site_title: (*untyped, **untyped) ?{ (?) -> untyped } -> untyped", line.(standing, [])

    own = standing.with(namespaces: standing.namespaces.map { _1.name == "ReceiptMailer::HelperMethods" ? _1.with(defined_methods: _1.defined_methods + [title]) : _1 })
    assert_equal "def site_title: (*untyped, **untyped) ?{ (?) -> untyped } -> untyped", line.(own, [contract])
  end

  def test_closed_members_share_a_scan_but_keep_their_own_receiver_side
    instance = MEMBER.with(closed: true)
    singleton = instance.with(owner: "#{OWNER}#{Sigfactory::Signatures::SINGLETON}", name: "lookup")
    contract = PATHS.with(typed: [instance, singleton])
    Dir.mktmpdir do |root|
      workspace = Sigfactory::Workspace.new(root, contracts: [contract])
      file = File.join(root, "app.rb")
      # One facts object for every read, so only the text can change the answer.
      given = facts
      # What the text may do to a record is written beside it.
      check = -> { workspace.send(:written_variables, ["app.rb"], given).reject { |key, _| key.start_with?("late ", "changed ") } }
      File.write(file, "module Extra\n  def self.controller_path = 1\n  def self.lookup = 2\nend")
      keys = [[instance, "controller_path"], [singleton, "lookup"]].map { |member, name| Sigfactory::Signatures.call_key(member, name) }
      assert_equal({ keys.last => "app.rb:3" }, check.call)
      File.write(file, "def later = target.prepend(Extra)")
      assert_equal({ **keys.to_h { [_1, "app.rb:1"] }, Sigfactory::ClosedWorld::MIXED => "Extra" }, check.call)
      File.write(file, "")
      assert_empty check.call
    end
  end

  def test_a_def_for_the_instances_of_a_test_class_leaves_a_class_method_typed
    instance = MEMBER.with(closed: true)
    singleton = instance.with(owner: "#{OWNER}#{Sigfactory::Signatures::SINGLETON}", name: "lookup")
    keys = [[instance, "controller_path"], [singleton, "lookup"]].map { |member, name| Sigfactory::Signatures.call_key(member, name) }
    Dir.mktmpdir do |root|
      workspace = Sigfactory::Workspace.new(root, contracts: [PATHS.with(typed: [instance, singleton])])
      File.write(File.join(root, "app.rb"), "")
      FileUtils.mkdir_p(File.join(root, "test"))
      given = facts
      check = lambda do |text|
        File.write(File.join(root, "test/card_test.rb"), text)
        workspace.send(:written_variables, ["app.rb"], given).slice(*keys)
      end
      assert_equal({ keys.first => "test/card_test.rb:2" }, check.("class CardTest < ActiveSupport::TestCase\n  def controller_path = 1\n  def lookup = 2\nend\n"))
      assert_equal({ keys.last => "test/card_test.rb:2" }, check.("class CardTest < ActiveSupport::TestCase\n  def self.lookup = 2\nend\n"))
      assert_equal({ keys.last => "test/card_test.rb:2" }, check.("module CardTest\n  def lookup = 2\nend\n"))
      assert_equal({ keys.last => "test/card_test.rb:2" }, check.("class CardTest < Other\n  def lookup = 2\nend\n"))
    end
  end

  def test_a_contract_that_stands_types_its_method_and_nothing_else
    bare = written(Shop.facts, [])
    typed = written(facts)
    assert_includes plain, UNTYPED
    assert_equal plain.sub(UNTYPED, TYPED), typed.fetch(FILE)
    assert_equal bare.except(FILE), typed.except(FILE)
    assert_empty reasons(facts)
    assert_equal Sigfactory::Signatures.untyped(Shop.facts, Shop.declarations, Shop.outlines), Sigfactory::Signatures.untyped(facts, Shop.declarations, Shop.outlines, [PATHS])
  end

  def test_the_checker_reads_the_type_through_a_class_of_the_apps
    assert_empty Probe.check(PROBE).map(&:to_s)
    assert_equal REFUSED, Probe.check(PROBE, facts: facts, contracts: [PATHS]).map(&:to_s)
    # Facts with the answers and no contract are the facts of another
    # sigfactory's contract: nothing is typed by them.
    assert_empty Probe.check(PROBE, facts: facts).map(&:to_s)
  end

  def test_a_premise_that_does_not_hold_leaves_the_method_untyped_and_says_why
    frame = ->(here) { ["sigfactory types it only while #{OWNER}#controller_path of actionpack is the method it checked, and here #{here}, so it stays untyped"] }
    {
      { digest: "bb" } => "the app's actionpack 8.1.0 has a body of that method that sigfactory has not checked",
      { state: "displaced", detail: "LoudPath is prepended and answers first" } => "LoudPath is prepended and answers first",
      { state: "missing", digest: nil, detail: "the file has no such def" } => "the file has no such def",
      { state: "unread", digest: nil, detail: "a node this form does not know" } => "sigfactory cannot read that method in the app's actionpack (a node this form does not know)"
    }.each do |body, here|
      assert_equal plain, written(facts(body: body)).fetch(FILE), here
      assert_equal frame.(here), reasons(facts(body: body))
    end
    assert_equal frame.("the app has not answered for that method"), reasons(facts.with(bodies: []))
    assert_equal frame.("the app has not answered for that method"), reasons(Shop.facts)
    assert_equal ["update sigfactory; until it has checked this actionpack, the method stays untyped"], fixes(facts(body: { digest: "bb" }))
    # No update of sigfactory brings the type back where another definition
    # answers in this app.
    assert_equal ["leave #{OWNER}#controller_path to actionpack, or declare this method in the app's own signature files if you know its type there"], fixes(facts(body: { state: "displaced", detail: "LoudPath is prepended and answers first" }))
  end

  # A member whose bodies call a method on self by its name stands on
  # what that method gives: an override the signatures do not show, as a
  # private one is not, leaves the member untyped. A module ahead counts
  # as read only where by: names its def of that name; one that by: names
  # for another method, as an app that reopens
  # ActionController::Instrumentation to define the status helper there,
  # holds a def nobody read. The owner's def must be the one read.
  def test_a_method_the_bodies_call_on_self_answered_ahead_leaves_it_untyped
    helper = "#{OWNER}#_path_of"
    read = C::Premise.new(gem: "actionpack", path: PATH, key: "#{helper}@0", bodies: %w[cc])
    calling = PATHS.with(premises: [PREMISE, read], typed: [MEMBER.with(by: ["#{OWNER}#controller_path", helper, "Chain#_path_of", "Loud#controller_path"], calls: [helper])])
    called = ->(ahead, at = {}) { F::TypedMethod.new(owner: OWNER, name: "_path_of", state: "defined", gem: "actionpack", path: PATH, defined_as: "def", defined_by: nil, reads: nil, ahead: ahead, **at) }
    with = lambda do |ahead, at = {}|
      base = facts
      body = F::Body.new(gem: "actionpack", version: "8.1.0", path: PATH, key: read.key, digest: "cc", state: "active", detail: nil)
      base.with(bodies: [*base.bodies, body], typed_methods: [*base.typed_methods, called.(ahead, at)])
    end
    frame = ->(here) { ["sigfactory has a type for it, and here #{here}, so it stays untyped"] }
    assert_includes C.typed([calling]), [OWNER, "_path_of", nil]
    assert_equal TYPED, written(with.([]), [calling]).fetch(FILE)[TYPED]
    assert_equal TYPED, written(with.([ahead("Chain", "module")]), [calling]).fetch(FILE)[TYPED]
    assert_equal plain, written(with.([ahead("ReceiptMailer", "class")]), [calling]).fetch(FILE)
    assert_equal frame.("ReceiptMailer answers _path_of ahead of #{OWNER}, which it calls on self"), reasons(with.([ahead("ReceiptMailer", "class")]), [calling])
    assert_equal plain, written(with.([ahead("Loud", "module")]), [calling]).fetch(FILE)
    assert_equal frame.("Loud answers _path_of ahead of #{OWNER}, which it calls on self"), reasons(with.([ahead("Loud", "module")]), [calling])
    assert_equal frame.("#{helper}, which it calls on self, is defined in config/initializers/paths.rb, not where the contract read it"),
                 reasons(with.([], { gem: nil, path: "config/initializers/paths.rb" }), [calling])
    unanswered = with.([]).then { _1.with(typed_methods: _1.typed_methods&.reject { |answer| answer.name == "_path_of" }) }
    assert_equal frame.("the app has not answered for #{helper}, which it calls on self"), reasons(unanswered, [calling])
  end

  # A version of the library with fewer optional keywords gets the type
  # without them. Every other difference of shape leaves it untyped.
  def test_a_method_with_fewer_optional_keywords_gets_the_type_without_them
    member = MEMBER.with(shape: "(untyped name, ?touch: untyped, ?order: untyped)",
                         type: "(::Symbol name, ?touch: ::Symbol) -> ::String | (::Symbol name, order: ::Symbol, ?touch: bool) -> nil | [T] (T name, ?order: T) { (T) -> void } -> (T | nil)")
    takes = ->(*rows) { rows.map { |kind, name| F::Parameter.new(kind:, name:) } }
    fitted = ->(*rows) { Sigfactory::Signatures.fitted(member, takes.(*rows)).then { [_1.shape, _1.type] } }
    assert_equal ["(untyped name, ?order: untyped)", "(::Symbol name) -> ::String | (::Symbol name, order: ::Symbol) -> nil | [T] (T name, ?order: T) { (T) -> void } -> (T | nil)"], fitted.(%w[req name], %w[key order])
    assert_equal ["(untyped name)", "(::Symbol name) -> ::String | [T] (T name) { (T) -> void } -> (T | nil)"], fitted.(%w[req name])
    written = Sigfactory::Signatures.fitted(member.with(type: "(?) -> bool"), takes.(%w[req name]))
    assert_equal ["(untyped name)", "(?) -> bool"], [written.shape, written.type]
    own = Sigfactory::Signatures.fitted(member.with(shape: "(untyped name, ?touch: untyped)", type: "(::Symbol name, ?touch: bool) -> instance"), takes.(%w[req name]))
    assert_equal ["(untyped name)", "(::Symbol name) -> instance"], [own.shape, own.type]
    # A keyword that the method does not name arrives in its **options.
    rest = member.with(shape: "(untyped name, ?touch: untyped, **untyped options)", type: "(::Symbol name, ?touch: bool, **untyped options) -> bool")
    assert_equal rest, Sigfactory::Signatures.fitted(rest, takes.(%w[req name], %w[keyrest options]))
    same = [member.shape, member.type]
    assert_equal same, fitted.(%w[req name], %w[key touch], %w[key order])
    [[%w[key order]], [%w[opt name]], [%w[req name], %w[keyreq touch]], [%w[req name], %w[key other]], [%w[req name], %w[key touch], %w[key order], %w[key other]], [%w[req title]]].each do |rows|
      assert_equal same, fitted.(*rows), rows.inspect
    end
  end

  def test_another_method_under_the_name_leaves_it_untyped_and_says_why
    frame = ->(here) { ["sigfactory has a type for it, and here #{here}, so it stays untyped"] }
    {
      { state: "absent", gem: nil, path: nil } => "#{OWNER} does not define it itself",
      { gem: nil, path: "config/initializers/paths.rb" } => "it is defined in config/initializers/paths.rb, not in actionpack/#{PATH}",
      { gem: "loud_paths", path: "lib/loud_paths.rb" } => "it is defined in loud_paths/lib/loud_paths.rb, not in actionpack/#{PATH}",
      { gem: nil, path: nil } => "it is defined where Ruby names no file, not in actionpack/#{PATH}",
      { ahead: [ahead("LoudPath", "module")] } => "LoudPath answers the name ahead of #{OWNER}",
      { ahead: [ahead("Rails::MailersController", "class"), ahead(nil, "module")] } => "a module with no name answers the name ahead of #{OWNER}",
      { ahead: [ahead(nil, "singleton")] } => "a singleton with no name answers the name ahead of #{OWNER}",
      # The singleton of a class the signatures know, which they give no
      # method of that name of its own.
      { ahead: [ahead("ReceiptMailer", "singleton")] } => "the singleton of ReceiptMailer answers the name ahead of #{OWNER}",
      # A class the signatures know that does not carry the name: the
      # app says it answers, and nothing sigfactory writes says so.
      { ahead: [ahead("ActionMailer::Base", "class")] } => "ActionMailer::Base answers the name ahead of #{OWNER}"
    }.each do |held, here|
      assert_equal plain, written(facts(held: held)).fetch(FILE), here
      assert_equal frame.(here), reasons(facts(held: held))
    end
    assert_equal frame.("the app has not answered for it"), reasons(facts.with(typed_methods: nil))
    assert_equal ["declare controller_path on the app's class in the app's own signature files if you know its type there"],
                 fixes(facts(held: { ahead: [ahead("LoudPath", "module")] }))

    takes = C::Contract.new(name: "paths", premises: [PREMISE], typed: [MEMBER.with(shape: "(untyped format)", type: "(::Symbol format) -> ::String")], guards: [], assumed: [])
    assert_equal frame.("it takes (), not (untyped format)"), reasons(facts, [takes])
    names = C::Contract.new(name: "paths", premises: [PREMISE], typed: [MEMBER.with(type: "() -> ::AbstractController::Path")], guards: [], assumed: [])
    assert_equal frame.("its type names AbstractController::Path, which no signature the app reads declares"), reasons(facts, [names])
    assert_equal plain, written(facts, [names]).fetch(FILE)
  end

  # The singleton of a class that no signature declares is reached by no
  # checked call, and one whose signature declares the method itself
  # carries its own member, so neither keeps the type away.
  def test_a_singleton_no_checked_call_reaches_through_the_mixin_leaves_it_typed
    assert_includes written(facts(held: { ahead: [ahead("NoSignature::Grammar", "singleton")] })).fetch(FILE), TYPED
    assert_includes written(facts(held: { ahead: [ahead("ActionMailer::Base", "singleton")] })).fetch(FILE), TYPED
  end

  # `DateTime.current` answers ahead of `Date.current` on DateTime, so a value
  # that is either class gives what both types say only where DateTime's own
  # has a type that is a Date too.
  def test_a_class_method_of_a_class_below_leaves_the_one_above_typed_where_it_has_a_type
    path, key = "lib/dates.rb", "Date::<<self#current@0"
    premise = PREMISE.with(path: path, key: key)
    above = MEMBER.with(owner: "Date::<<self", name: "current", path: path, type: "() -> ::Date")
    below = above.with(owner: "DateTime::<<self", type: "() -> ::DateTime")
    told = facts(body: { path: path, key: key }).then do |base|
      row = (base.typed_methods&.first || flunk).with(owner: "Date::<<self", name: "current", path: path, ahead: [ahead("DateTime", "singleton")])
      base.with(typed_methods: [row, row.with(owner: "DateTime::<<self", ahead: [])])
    end
    line = ->(*members) { written(told, [C::Contract.new(name: "dates", premises: [premise], typed: members, guards: [], assumed: [])]).fetch("date.rbs")[/def self\.current: .*/] }
    assert_equal "def self.current: () -> ::Date", line.(above, below)
    [[above], [above, below.with(type: "() -> ::Date | nil")], [above, below.with(type: "() -> ::Time")], [above, below.with(shape: "(untyped)", type: "(untyped) -> ::DateTime")]].each do |members|
      refute_equal "def self.current: () -> ::Date", line.(*members)
    end
  end

  # A module that a library includes in classes of its own alone, as Action
  # View does in the objects that build its form fields, answers a checked
  # call only where a signature names one of those classes.
  def test_a_module_ahead_in_classes_no_signature_names_leaves_it_typed
    fields = ->(*within) { { ahead: [F::Ahead.new(name: "Fields::Paths", kind: "module", within: within)] } }
    assert_includes written(facts(held: fields.("NoSignature::TextField", "NoSignature::Base"))).fetch(FILE), TYPED
    assert_equal plain, written(facts(held: fields.("NoSignature::TextField", "ActionMailer::Base"))).fetch(FILE)
    assert_equal ["sigfactory has a type for it, and here Fields::Paths answers the name ahead of #{OWNER}, so it stays untyped"],
                 reasons(facts(held: fields.("NoSignature::TextField", "ActionMailer::Base")))
  end

  # A subclass that defines the name itself carries its own member, so the
  # checker reads that one for the subclass and the contract's for the rest.
  def test_a_class_that_answers_the_name_itself_keeps_its_own_member
    own = F::Method.new(name: "controller_path", singleton: false, visibility: "public", parameters: [])
    mailer = Shop.facts.namespace("ReceiptMailer") or flunk("the shop has no ReceiptMailer")
    base = Shop.facts.with(namespaces: Shop.facts.namespaces.map { _1.name == "ReceiptMailer" ? mailer.with(defined_methods: mailer.defined_methods + [own]) : _1 })
    shadowed = facts(held: { ahead: [ahead("ReceiptMailer", "class"), ahead("Rails::MailersController", "class")] }, base: base)
    assert_includes written(shadowed).fetch(FILE), TYPED
    assert_empty Probe.check(PROBE, facts: shadowed, contracts: [PATHS]).map(&:to_s)
    assert_equal ["app/probe.rb:1:39: [error] Type `::String` does not have method `fold`"],
                 Probe.check("ActionMailer::Base.new.controller_path.fold\n", facts: shadowed, contracts: [PATHS]).map(&:to_s)
  end

  # The app's own signature of the owner is the app's word, and a method
  # the skeleton does not write has nothing to type.
  def test_a_contract_adds_nothing_to_what_the_skeleton_does_not_write
    elsewhere = C::Contract.new(name: "paths", premises: [PREMISE], typed: [MEMBER.with(owner: "AbstractController::Paths"), MEMBER.with(name: "controller_route"),
                                                                             MEMBER.with(owner: "Order", name: "total")], guards: [], assumed: [])
    assert_equal written(Shop.facts, []), written(facts, [elsewhere])
    assert_equal Sigfactory::Signatures.untyped(Shop.facts, Shop.declarations, Shop.outlines), Sigfactory::Signatures.untyped(facts, Shop.declarations, Shop.outlines, [elsewhere])
  end

  # A method that a line such as `delegate` defines: the type stands only
  # where the app answers that same line, and a type of a def only where
  # the app answers a def.
  def test_the_line_that_defines_the_method_is_the_one_that_was_checked
    frame = ->(here) { ["sigfactory has a type for it, and here #{here}, so it stays untyped"] }
    line = C::Contract.new(name: "paths", premises: [PREMISE], typed: [MEMBER.with(defined_by: "dd", statement: "delegate :controller_path, to: :class")], guards: [], assumed: [])
    statement = { defined_as: "statement", defined_by: "dd" }
    assert_equal plain.sub(UNTYPED, TYPED), written(facts(held: statement), [line]).fetch(FILE)
    assert_empty reasons(facts(held: statement), [line])
    other = "it is defined by another line of actionpack/#{PATH} than the one sigfactory checked"
    [{ defined_as: "statement", defined_by: "ee" }, { defined_as: "def", defined_by: nil }, { defined_as: "unread", defined_by: nil }].each do |held|
      assert_equal plain, written(facts(held: held), [line]).fetch(FILE), held.inspect
      assert_equal frame.(other), reasons(facts(held: held), [line])
    end
    no_def = "it is defined by a line of actionpack/#{PATH} that is no def of it"
    [statement, { defined_as: "unread", defined_by: nil }].each do |held|
      assert_equal plain, written(facts(held: held)).fetch(FILE), held.inspect
      assert_equal frame.(no_def), reasons(facts(held: held))
    end
  end

  # A body that calls a method of Ruby's own (core:) stands where Ruby
  # answers it, or a def that the contract read for it: one of its name, or
  # the one core_as names. Another def of by: gives another type.
  def test_a_method_of_rubys_own_that_the_body_calls_is_rubys_or_one_read
    named = PATHS.with(typed: [MEMBER.with(core: ["Module#name"])])
    called = named.with(typed: [named.typed.first.with(core_as: { "Module#name" => "#{OWNER}#controller_path" })])
    ran = { owner: "Module", name: "name", state: "defined", gem: nil, path: nil, defined_as: "ruby", defined_by: "Module#name", reads: nil, ahead: [] }
    app = ->(**row) { facts.then { |given| given.with(typed_methods: given.typed_methods + [F::TypedMethod.new(**ran, **row)]) } }
    assert_equal plain.sub(UNTYPED, TYPED), written(app.(), [called]).fetch(FILE)
    read = { gem: "actionpack", path: PATH, defined_as: "library", defined_by: "#{OWNER}#controller_path" }
    assert_equal plain.sub(UNTYPED, TYPED), written(app.(**read), [called]).fetch(FILE)
    assert_equal plain, written(app.(**read), [named]).fetch(FILE)
    assert_equal ["sigfactory has a type for it, and here Module#name, which it calls, is answered by #{OWNER}#controller_path in actionpack/#{PATH}, so it stays untyped"], reasons(app.(**read), [named])
    # The member is not closed: a def of its own name in the app takes
    # nothing away, and one of the method it calls does.
    replaced = ->(name) { Sigfactory::Signatures.of(app.(), Shop.declarations, Shop.outlines, [called], written: { Sigfactory::Signatures.call_key(called.typed.first, name) => "app/late.rb:3" }).fetch(FILE) }
    assert_equal [plain.sub(UNTYPED, TYPED), plain], %w[controller_path name].map(&replaced)
    { app.(state: "absent", defined_as: "library", defined_by: nil) => "Module#name, which it calls, is not there",
      app.(gem: "loud", path: "lib/loud.rb", defined_as: "library", defined_by: "Loud#name") => "Module#name, which it calls, is answered by Loud#name in loud/lib/loud.rb",
      app.(defined_as: "library", defined_by: "Module#to_s") => "Module#name, which it calls, is answered by Module#to_s",
      app.(defined_as: "compiled", defined_by: "Module#to_s") => "Module#name, which it calls, is answered by Module#to_s",
      app.(**read, path: "lib/other.rb") => "Module#name, which it calls, is answered by #{OWNER}#controller_path in actionpack/lib/other.rb",
      facts => "the app has not answered for Module#name, which it calls" }.each do |given, why|
      assert_equal plain, written(given, [called]).fetch(FILE), why
      assert_equal ["sigfactory has a type for it, and here #{why}, so it stays untyped"], reasons(given, [called])
    end
  end

  # Another name of a method: Ruby says which one it was made of, and no
  # file where that one is Ruby's own.
  def test_an_alias_is_typed_where_it_is_one_of_the_method_that_was_checked
    aliased = PATHS.with(typed: [MEMBER.with(alias_of: "name")])
    ran = { owner: OWNER, name: "controller_path", state: "defined", gem: nil, path: nil, defined_as: "ruby", defined_by: "Module#name", reads: nil, ahead: [] }
    app = ->(**row) { facts(held: { gem: nil, path: nil, defined_as: "unread" }).then { |given| given.with(typed_methods: given.typed_methods + [F::TypedMethod.new(**ran, **row)]) } }
    [{}, { defined_as: "compiled" }].each { assert_equal plain.sub(UNTYPED, TYPED), written(app.(**_1), [aliased]).fetch(FILE) }
    assert_equal plain.sub(UNTYPED, TYPED), written(app.(gem: "actionpack", path: PATH, defined_as: "library", defined_by: "#{OWNER}#name"), [aliased]).fetch(FILE)
    { app.(defined_by: "Module#to_s") => "it is no alias of name, which the type is for",
      app.(defined_as: "library", defined_by: "Module#name") => "it is an alias of a method that Ruby does not define",
      app.(gem: "loud", path: "lib/loud.rb", defined_as: "library", defined_by: "Loud#name") => "it is an alias of a method that Ruby does not define",
      facts => "the app has not answered for what it is an alias of" }.each do |given, why|
      assert_equal plain, written(given, [aliased]).fetch(FILE), why
      assert_equal ["sigfactory has a type for it, and here #{why}, so it stays untyped"], reasons(given, [aliased])
    end
  end

  # A body that reads a value from the object's own variables (variables:)
  # stands where no file of the app writes one.
  def test_persisted_needs_both_flags_to_have_the_usual_negation
    # Ruby dispatches ! on the first truthy flag or the second flag.
    # Either can be replaced with an object whose ! returns an integer.
    result = lambda do |written|
      files = Sigfactory::Signatures.of(Shop.facts, Shop.declarations, Shop.outlines, Sigfactory::Contracts.shipped, written:)
      files.fetch("active_record/persistence.rbs").lines.find { _1.include?("def persisted?:") }
    end
    assert_equal "  def persisted?: () -> bool\n", result.call({})
    %w[@new_record @destroyed].each do |flag|
      assert_match(/ -> untyped$/, result.call({ flag => "app/models/order.rb" }), flag)
    end
  end

  def test_a_method_that_reads_the_objects_variables_is_untyped_where_the_app_writes_one
    reading = PATHS.with(typed: [MEMBER.with(variables: %w[@name @path])])
    app = ->(*names) { Sigfactory::Signatures.of(facts, Shop.declarations, Shop.outlines, [reading], written: names.to_h { [_1, "app/models/order.rb"] }).fetch(FILE) }
    assert_equal plain.sub(UNTYPED, TYPED), app.("@other")
    %w[@name @path].each { assert_equal plain, app.(_1) }
    untyped = Sigfactory::Signatures.untyped(facts, Shop.declarations, Shop.outlines, [reading], written: { "@path" => "app/models/order.rb" }).filter_map { |owner, entry| entry.reason if owner == OWNER && entry.subject == "method controller_path" }
    assert_equal ["sigfactory has a type for it as a method that reads @path, and a file of the app writes @path (app/models/order.rb), so it stays untyped"], untyped
  end

  # A type of Ruby's own reader of a variable is written where the app's
  # method reads that variable, wherever the line that made it is, and
  # nowhere a file of the app writes the variable too.
  def test_a_reader_is_typed_where_it_reads_the_variable_and_only_the_library_writes_it
    frame = ->(here) { ["sigfactory has a type for it, and here #{here}, so it stays untyped"] }
    reader = C::Contract.new(name: "paths", premises: [PREMISE], typed: [MEMBER.with(reads: "@_controller_path")], guards: [], assumed: ["a request is under way"])
    held = { gem: "activesupport", path: "lib/active_support/core_ext/module/attr_internal.rb", defined_as: "statement", defined_by: "ff", reads: "@_controller_path" }
    assert_equal plain.sub(UNTYPED, TYPED), written(facts(held: held), [reader]).fetch(FILE)
    assert_empty reasons(facts(held: held), [reader])
    assert_equal [["#{OWNER}#controller_path", "a request is under way"]], Sigfactory::Signatures.assumed(facts(held: held), Shop.declarations, Shop.outlines, [reader])
    assert_equal frame.("it is no attribute reader of @_controller_path, which the type is for"), reasons(facts(held: held.merge(reads: nil)), [reader])
    assert_equal frame.("it reads @controller_path, not @_controller_path"), reasons(facts(held: held.merge(reads: "@controller_path")), [reader])
    assert_empty Sigfactory::Signatures.assumed(facts(held: held.merge(reads: nil)), Shop.declarations, Shop.outlines, [reader])
    # The ledger names both the contract and its sentence for each call.
    assert_equal({ "::#{OWNER}#controller_path" => ["contract:paths", "assumed:a request is under way"] }, hypotheses(facts(held: held), reader))
    assert_empty hypotheses(facts(held: held.merge(reads: nil)), reader)
    # A method of the same name that reads a variable is no def.
    assert_equal frame.("it is an attribute reader of @controller_path, not the method sigfactory checked"), reasons(facts(held: { reads: "@controller_path" }))

    app = { "@_controller_path" => "app/controllers/orders_controller.rb" }
    untyped = Sigfactory::Signatures.untyped(facts(held: held), Shop.declarations, Shop.outlines, [reader], written: app).select { |owner, entry| owner == OWNER && entry.subject == "method controller_path" }
    assert_equal [["sigfactory has a type for it as a reader of @_controller_path, and a file of the app writes @_controller_path (app/controllers/orders_controller.rb), so it stays untyped",
                   "leave @_controller_path to actionpack, or declare controller_path on the app's class in the app's own signature files if you know its type there"]],
                 untyped.map { [_2.reason, _2.fix] }
    assert_equal plain, Sigfactory::Signatures.of(facts(held: held), Shop.declarations, Shop.outlines, [reader], written: app).fetch(FILE)
    # A call of the app's of a public writer of the variable is a write too.
    pressed = C::Contract.new(name: "paths", premises: [PREMISE], typed: [MEMBER.with(reads: "@_controller_path", writers: ["controller_path="])], guards: [], assumed: [])
    called = { "controller_path=" => "app/controllers/orders_controller.rb" }
    untyped = Sigfactory::Signatures.untyped(facts(held: held), Shop.declarations, Shop.outlines, [pressed], written: called).select { |owner, entry| owner == OWNER && entry.subject == "method controller_path" }
    assert_equal [["sigfactory has a type for it as a reader of @_controller_path, and a file of the app calls controller_path= (app/controllers/orders_controller.rb), " \
                   "which writes any value it is given there, so it stays untyped",
                   "leave controller_path= to actionpack, or declare controller_path on the app's class in the app's own signature files if you know its type there"]],
                 untyped.map { [_2.reason, _2.fix] }
    assert_equal plain.sub(UNTYPED, TYPED), written(facts(held: held), [pressed]).fetch(FILE)
    # A method that reads the variable through the reader stands on the
    # same writes and calls, with no attribute reader of its own.
    line = { gem: "actionpack", path: PATH, defined_as: "statement", defined_by: "dd" }
    through = C::Contract.new(name: "paths", premises: [PREMISE], typed: [MEMBER.with(defined_by: "dd", statement: "delegate :controller_path, to: :paths", reaches: "@_controller_path", writers: ["controller_path="])], guards: [], assumed: [])
    assert_equal plain.sub(UNTYPED, TYPED), written(facts(held: line), [through]).fetch(FILE)
    reasons = ->(app) { Sigfactory::Signatures.untyped(facts(held: line), Shop.declarations, Shop.outlines, [through], written: app).select { |owner, entry| owner == OWNER && entry.subject == "method controller_path" }.map { _2.reason } }
    assert_equal ["sigfactory has a type for it as a method that reads @_controller_path, and a file of the app writes @_controller_path (app/controllers/orders_controller.rb), so it stays untyped"], reasons.(app)
    assert_equal ["sigfactory has a type for it as a method that reads @_controller_path, and a file of the app calls controller_path= (app/controllers/orders_controller.rb), " \
                  "which writes any value it is given there, so it stays untyped"], reasons.(called)
  end

  # The calls whose type rests on the premise on values a library holds, by
  # the name the checker gives the method: a method of a class's own object
  # is `Time.zone` there and `Time::<<self#zone` in a contract, and one that
  # is looked up under the wrong name loses the premise from the ledger.
  def test_the_ledger_finds_the_premise_of_each_value_the_shop_gets
    resting = hypotheses(Shop.facts, *C.shipped).select { |_, sentences| sentences.include?("assumed:#{C::LIBRARY_VALUES}") }
    assert_equal <<~CALLS, resting.keys.sort.map { "#{_1}\n" }.join
      ::ActionController::Base#flash
      ::ActionController::Base::HelperMethods#cookies
      ::ActionController::Cookies#cookies
      ::ActionController::Instrumentation#send_file
      ::ActionController::Metal#headers
      ::ActionController::Metal#request
      ::ActionController::Metal#response
      ::ActionController::Metal#session
      ::ActionController::MimeResponds#respond_to
      ::ActionDispatch::Cookies::ChainedCookieJars#encrypted
      ::ActionDispatch::Cookies::ChainedCookieJars#permanent
      ::ActionDispatch::Cookies::ChainedCookieJars#signed
      ::ActionDispatch::Response#headers
      ::ActionDispatch::TestProcess#cookies
      ::ActionMailer::Base#headers
      ::ActionMailer::Base#mail
      ::ActionMailer::Base#message
      ::ActionMailer::MessageDelivery#deliver_later
      ::ActionMailer::MessageDelivery#deliver_later!
      ::ActionMailer::MessageDelivery#deliver_now
      ::ActionView::Helpers::AssetTagHelper#image_tag
      ::ActionView::Helpers::CaptureHelper#capture
      ::ActionView::Helpers::ControllerHelper#cookies
      ::ActionView::Helpers::ControllerHelper#flash
      ::ActionView::Helpers::ControllerHelper#session
      ::ActionView::Helpers::FormHelper#form_with
      ::ActionView::Helpers::FormTagHelper#button_tag
      ::ActionView::Helpers::OutputSafetyHelper#raw
      ::ActionView::Helpers::OutputSafetyHelper#safe_join
      ::ActionView::Helpers::SanitizeHelper#sanitize
      ::ActionView::Helpers::TagHelper#content_tag
      ::ActionView::Helpers::TagHelper#tag
      ::ActionView::Helpers::TagHelper::TagBuilder#a
      ::ActionView::Helpers::TagHelper::TagBuilder#abbr
      ::ActionView::Helpers::TagHelper::TagBuilder#address
      ::ActionView::Helpers::TagHelper::TagBuilder#animate
      ::ActionView::Helpers::TagHelper::TagBuilder#animate_motion
      ::ActionView::Helpers::TagHelper::TagBuilder#animate_transform
      ::ActionView::Helpers::TagHelper::TagBuilder#area
      ::ActionView::Helpers::TagHelper::TagBuilder#article
      ::ActionView::Helpers::TagHelper::TagBuilder#aside
      ::ActionView::Helpers::TagHelper::TagBuilder#audio
      ::ActionView::Helpers::TagHelper::TagBuilder#b
      ::ActionView::Helpers::TagHelper::TagBuilder#base
      ::ActionView::Helpers::TagHelper::TagBuilder#bdi
      ::ActionView::Helpers::TagHelper::TagBuilder#bdo
      ::ActionView::Helpers::TagHelper::TagBuilder#blockquote
      ::ActionView::Helpers::TagHelper::TagBuilder#body
      ::ActionView::Helpers::TagHelper::TagBuilder#br
      ::ActionView::Helpers::TagHelper::TagBuilder#button
      ::ActionView::Helpers::TagHelper::TagBuilder#canvas
      ::ActionView::Helpers::TagHelper::TagBuilder#caption
      ::ActionView::Helpers::TagHelper::TagBuilder#circle
      ::ActionView::Helpers::TagHelper::TagBuilder#cite
      ::ActionView::Helpers::TagHelper::TagBuilder#code
      ::ActionView::Helpers::TagHelper::TagBuilder#col
      ::ActionView::Helpers::TagHelper::TagBuilder#colgroup
      ::ActionView::Helpers::TagHelper::TagBuilder#data
      ::ActionView::Helpers::TagHelper::TagBuilder#datalist
      ::ActionView::Helpers::TagHelper::TagBuilder#dd
      ::ActionView::Helpers::TagHelper::TagBuilder#del
      ::ActionView::Helpers::TagHelper::TagBuilder#details
      ::ActionView::Helpers::TagHelper::TagBuilder#dfn
      ::ActionView::Helpers::TagHelper::TagBuilder#dialog
      ::ActionView::Helpers::TagHelper::TagBuilder#div
      ::ActionView::Helpers::TagHelper::TagBuilder#dl
      ::ActionView::Helpers::TagHelper::TagBuilder#dt
      ::ActionView::Helpers::TagHelper::TagBuilder#ellipse
      ::ActionView::Helpers::TagHelper::TagBuilder#em
      ::ActionView::Helpers::TagHelper::TagBuilder#embed
      ::ActionView::Helpers::TagHelper::TagBuilder#fieldset
      ::ActionView::Helpers::TagHelper::TagBuilder#figcaption
      ::ActionView::Helpers::TagHelper::TagBuilder#figure
      ::ActionView::Helpers::TagHelper::TagBuilder#footer
      ::ActionView::Helpers::TagHelper::TagBuilder#form
      ::ActionView::Helpers::TagHelper::TagBuilder#h1
      ::ActionView::Helpers::TagHelper::TagBuilder#h2
      ::ActionView::Helpers::TagHelper::TagBuilder#h3
      ::ActionView::Helpers::TagHelper::TagBuilder#h4
      ::ActionView::Helpers::TagHelper::TagBuilder#h5
      ::ActionView::Helpers::TagHelper::TagBuilder#h6
      ::ActionView::Helpers::TagHelper::TagBuilder#head
      ::ActionView::Helpers::TagHelper::TagBuilder#header
      ::ActionView::Helpers::TagHelper::TagBuilder#hgroup
      ::ActionView::Helpers::TagHelper::TagBuilder#hr
      ::ActionView::Helpers::TagHelper::TagBuilder#html
      ::ActionView::Helpers::TagHelper::TagBuilder#i
      ::ActionView::Helpers::TagHelper::TagBuilder#iframe
      ::ActionView::Helpers::TagHelper::TagBuilder#img
      ::ActionView::Helpers::TagHelper::TagBuilder#input
      ::ActionView::Helpers::TagHelper::TagBuilder#ins
      ::ActionView::Helpers::TagHelper::TagBuilder#kbd
      ::ActionView::Helpers::TagHelper::TagBuilder#keygen
      ::ActionView::Helpers::TagHelper::TagBuilder#label
      ::ActionView::Helpers::TagHelper::TagBuilder#legend
      ::ActionView::Helpers::TagHelper::TagBuilder#li
      ::ActionView::Helpers::TagHelper::TagBuilder#line
      ::ActionView::Helpers::TagHelper::TagBuilder#link
      ::ActionView::Helpers::TagHelper::TagBuilder#main
      ::ActionView::Helpers::TagHelper::TagBuilder#map
      ::ActionView::Helpers::TagHelper::TagBuilder#mark
      ::ActionView::Helpers::TagHelper::TagBuilder#menu
      ::ActionView::Helpers::TagHelper::TagBuilder#meta
      ::ActionView::Helpers::TagHelper::TagBuilder#meter
      ::ActionView::Helpers::TagHelper::TagBuilder#nav
      ::ActionView::Helpers::TagHelper::TagBuilder#noscript
      ::ActionView::Helpers::TagHelper::TagBuilder#object
      ::ActionView::Helpers::TagHelper::TagBuilder#ol
      ::ActionView::Helpers::TagHelper::TagBuilder#optgroup
      ::ActionView::Helpers::TagHelper::TagBuilder#option
      ::ActionView::Helpers::TagHelper::TagBuilder#output
      ::ActionView::Helpers::TagHelper::TagBuilder#p
      ::ActionView::Helpers::TagHelper::TagBuilder#path
      ::ActionView::Helpers::TagHelper::TagBuilder#picture
      ::ActionView::Helpers::TagHelper::TagBuilder#polygon
      ::ActionView::Helpers::TagHelper::TagBuilder#polyline
      ::ActionView::Helpers::TagHelper::TagBuilder#portal
      ::ActionView::Helpers::TagHelper::TagBuilder#pre
      ::ActionView::Helpers::TagHelper::TagBuilder#progress
      ::ActionView::Helpers::TagHelper::TagBuilder#q
      ::ActionView::Helpers::TagHelper::TagBuilder#rect
      ::ActionView::Helpers::TagHelper::TagBuilder#rp
      ::ActionView::Helpers::TagHelper::TagBuilder#rt
      ::ActionView::Helpers::TagHelper::TagBuilder#ruby
      ::ActionView::Helpers::TagHelper::TagBuilder#s
      ::ActionView::Helpers::TagHelper::TagBuilder#samp
      ::ActionView::Helpers::TagHelper::TagBuilder#script
      ::ActionView::Helpers::TagHelper::TagBuilder#search
      ::ActionView::Helpers::TagHelper::TagBuilder#section
      ::ActionView::Helpers::TagHelper::TagBuilder#select
      ::ActionView::Helpers::TagHelper::TagBuilder#set
      ::ActionView::Helpers::TagHelper::TagBuilder#slot
      ::ActionView::Helpers::TagHelper::TagBuilder#small
      ::ActionView::Helpers::TagHelper::TagBuilder#source
      ::ActionView::Helpers::TagHelper::TagBuilder#span
      ::ActionView::Helpers::TagHelper::TagBuilder#stop
      ::ActionView::Helpers::TagHelper::TagBuilder#strong
      ::ActionView::Helpers::TagHelper::TagBuilder#style
      ::ActionView::Helpers::TagHelper::TagBuilder#sub
      ::ActionView::Helpers::TagHelper::TagBuilder#summary
      ::ActionView::Helpers::TagHelper::TagBuilder#sup
      ::ActionView::Helpers::TagHelper::TagBuilder#table
      ::ActionView::Helpers::TagHelper::TagBuilder#tbody
      ::ActionView::Helpers::TagHelper::TagBuilder#td
      ::ActionView::Helpers::TagHelper::TagBuilder#template
      ::ActionView::Helpers::TagHelper::TagBuilder#textarea
      ::ActionView::Helpers::TagHelper::TagBuilder#tfoot
      ::ActionView::Helpers::TagHelper::TagBuilder#th
      ::ActionView::Helpers::TagHelper::TagBuilder#thead
      ::ActionView::Helpers::TagHelper::TagBuilder#time
      ::ActionView::Helpers::TagHelper::TagBuilder#title
      ::ActionView::Helpers::TagHelper::TagBuilder#tr
      ::ActionView::Helpers::TagHelper::TagBuilder#track
      ::ActionView::Helpers::TagHelper::TagBuilder#u
      ::ActionView::Helpers::TagHelper::TagBuilder#ul
      ::ActionView::Helpers::TagHelper::TagBuilder#use
      ::ActionView::Helpers::TagHelper::TagBuilder#var
      ::ActionView::Helpers::TagHelper::TagBuilder#video
      ::ActionView::Helpers::TagHelper::TagBuilder#view
      ::ActionView::Helpers::TagHelper::TagBuilder#wbr
      ::ActionView::Helpers::UrlHelper#button_to
      ::ActionView::Helpers::UrlHelper#link_to
      ::ActiveJob::ConfiguredJob#perform_later
      ::ActiveJob::Core::ClassMethods#set
      ::ActiveJob::Enqueuing::ClassMethods#perform_later
      ::ActiveModel::Validations#errors
      ::ActiveModel::Validations#valid?
      ::ActiveRecord::AutosaveAssociation#marked_for_destruction?
      ::ActiveRecord::Core#readonly?
      ::ActiveRecord::Persistence#destroyed?
      ::ActiveRecord::Persistence#new_record?
      ::ActiveRecord::Persistence#persisted?
      ::ActiveRecord::Persistence#previously_new_record?
      ::ActiveRecord::Persistence#previously_persisted?
      ::ActiveRecord::SignedId#signed_id
      ::ActiveRecord::TokenFor#generate_token_for
      ::ActiveRecord::Validations#valid?
      ::ActiveSupport::CachingKeyGenerator#generate_key
      ::ActiveSupport::Digest.hexdigest
      ::ActiveSupport::Duration#%
      ::ActiveSupport::Duration#*
      ::ActiveSupport::Duration#+
      ::ActiveSupport::Duration#-
      ::ActiveSupport::Duration#-@
      ::ActiveSupport::Duration#after
      ::ActiveSupport::Duration#ago
      ::ActiveSupport::Duration#before
      ::ActiveSupport::Duration#from_now
      ::ActiveSupport::Duration#since
      ::ActiveSupport::Duration#to_i
      ::ActiveSupport::Duration#until
      ::ActiveSupport::EnvironmentInquirer#development?
      ::ActiveSupport::EnvironmentInquirer#local?
      ::ActiveSupport::EnvironmentInquirer#production?
      ::ActiveSupport::EnvironmentInquirer#test?
      ::ActiveSupport::JSON.encode
      ::ActiveSupport::MessageVerifier#generate
      ::ActiveSupport::TimeWithZone#+
      ::ActiveSupport::TimeWithZone#-
      ::ActiveSupport::TimeWithZone#advance
      ::ActiveSupport::TimeWithZone#after?
      ::ActiveSupport::TimeWithZone#ago
      ::ActiveSupport::TimeWithZone#before?
      ::ActiveSupport::TimeWithZone#between?
      ::ActiveSupport::TimeWithZone#change
      ::ActiveSupport::TimeWithZone#day
      ::ActiveSupport::TimeWithZone#future?
      ::ActiveSupport::TimeWithZone#hour
      ::ActiveSupport::TimeWithZone#httpdate
      ::ActiveSupport::TimeWithZone#in
      ::ActiveSupport::TimeWithZone#iso8601
      ::ActiveSupport::TimeWithZone#mday
      ::ActiveSupport::TimeWithZone#min
      ::ActiveSupport::TimeWithZone#mon
      ::ActiveSupport::TimeWithZone#month
      ::ActiveSupport::TimeWithZone#next_day?
      ::ActiveSupport::TimeWithZone#nsec
      ::ActiveSupport::TimeWithZone#past?
      ::ActiveSupport::TimeWithZone#prev_day?
      ::ActiveSupport::TimeWithZone#rfc2822
      ::ActiveSupport::TimeWithZone#rfc3339
      ::ActiveSupport::TimeWithZone#rfc822
      ::ActiveSupport::TimeWithZone#sec
      ::ActiveSupport::TimeWithZone#since
      ::ActiveSupport::TimeWithZone#strftime
      ::ActiveSupport::TimeWithZone#to_date
      ::ActiveSupport::TimeWithZone#to_f
      ::ActiveSupport::TimeWithZone#to_formatted_s
      ::ActiveSupport::TimeWithZone#to_fs
      ::ActiveSupport::TimeWithZone#to_i
      ::ActiveSupport::TimeWithZone#to_s
      ::ActiveSupport::TimeWithZone#today?
      ::ActiveSupport::TimeWithZone#tomorrow?
      ::ActiveSupport::TimeWithZone#tv_sec
      ::ActiveSupport::TimeWithZone#usec
      ::ActiveSupport::TimeWithZone#wday
      ::ActiveSupport::TimeWithZone#xmlschema
      ::ActiveSupport::TimeWithZone#yday
      ::ActiveSupport::TimeWithZone#year
      ::ActiveSupport::TimeWithZone#yesterday?
      ::ActiveSupport::TimeZone#at
      ::ActiveSupport::TimeZone#local
      ::ActiveSupport::TimeZone#now
      ::ActiveSupport::TimeZone#today
      ::ActiveSupport::TimeZone#tomorrow
      ::ActiveSupport::TimeZone#yesterday
      ::Array#compact_blank
      ::Array#to_sentence
      ::Date#all_day
      ::Date#all_month
      ::Date#all_quarter
      ::Date#all_week
      ::Date#all_year
      ::Date#at_beginning_of_month
      ::Date#at_beginning_of_quarter
      ::Date#at_beginning_of_week
      ::Date#at_beginning_of_year
      ::Date#at_end_of_month
      ::Date#at_end_of_quarter
      ::Date#at_end_of_week
      ::Date#at_end_of_year
      ::Date#beginning_of_month
      ::Date#beginning_of_quarter
      ::Date#beginning_of_week
      ::Date#beginning_of_year
      ::Date#days_ago
      ::Date#days_since
      ::Date#end_of_month
      ::Date#end_of_quarter
      ::Date#end_of_week
      ::Date#end_of_year
      ::Date#last_month
      ::Date#last_quarter
      ::Date#last_week
      ::Date#last_year
      ::Date#monday
      ::Date#months_ago
      ::Date#months_since
      ::Date#next_occurring
      ::Date#next_quarter
      ::Date#next_week
      ::Date#on_weekday?
      ::Date#on_weekend?
      ::Date#prev_occurring
      ::Date#prev_quarter
      ::Date#prev_week
      ::Date#quarter
      ::Date#sunday
      ::Date#tomorrow
      ::Date#weeks_ago
      ::Date#weeks_since
      ::Date#years_ago
      ::Date#years_since
      ::Date#yesterday
      ::Date.current
      ::Date.tomorrow
      ::Date.yesterday
      ::DateAndTime::Zones#in_time_zone
      ::DateTime.current
      ::Hash#compact_blank
      ::Integer#month
      ::Integer#months
      ::Integer#year
      ::Integer#years
      ::Numeric#day
      ::Numeric#days
      ::Numeric#fortnight
      ::Numeric#fortnights
      ::Numeric#hour
      ::Numeric#hours
      ::Numeric#minute
      ::Numeric#minutes
      ::Numeric#second
      ::Numeric#seconds
      ::Numeric#week
      ::Numeric#weeks
      ::Rails.application
      ::Rails.configuration
      ::Rails.env
      ::Rails.public_path
      ::Rails.root
      ::Rails::Application#config
      ::Rails::Application#key_generator
      ::Rails::Application#message_verifier
      ::Rails::Engine::Configuration#root
      ::Shop::Application#routes
      ::String#demodulize
      ::String#html_safe
      ::String#humanize
      ::String#inquiry
      ::String#parameterize
      ::String#pluralize
      ::String#remove
      ::String#remove!
      ::String#singularize
      ::String#squish
      ::String#truncate
      ::String#underscore
      ::Time#advance
      ::Time#ago
      ::Time#all_day
      ::Time#all_month
      ::Time#all_quarter
      ::Time#all_week
      ::Time#all_year
      ::Time#at_beginning_of_day
      ::Time#at_beginning_of_hour
      ::Time#at_beginning_of_minute
      ::Time#at_beginning_of_month
      ::Time#at_beginning_of_quarter
      ::Time#at_beginning_of_week
      ::Time#at_beginning_of_year
      ::Time#at_end_of_day
      ::Time#at_end_of_hour
      ::Time#at_end_of_minute
      ::Time#at_end_of_month
      ::Time#at_end_of_quarter
      ::Time#at_end_of_week
      ::Time#at_end_of_year
      ::Time#at_midday
      ::Time#at_middle_of_day
      ::Time#at_midnight
      ::Time#at_noon
      ::Time#beginning_of_day
      ::Time#beginning_of_hour
      ::Time#beginning_of_minute
      ::Time#beginning_of_month
      ::Time#beginning_of_quarter
      ::Time#beginning_of_week
      ::Time#beginning_of_year
      ::Time#change
      ::Time#days_ago
      ::Time#days_since
      ::Time#end_of_day
      ::Time#end_of_hour
      ::Time#end_of_minute
      ::Time#end_of_month
      ::Time#end_of_quarter
      ::Time#end_of_week
      ::Time#end_of_year
      ::Time#in
      ::Time#last_month
      ::Time#last_quarter
      ::Time#last_week
      ::Time#last_year
      ::Time#midday
      ::Time#middle_of_day
      ::Time#midnight
      ::Time#monday
      ::Time#months_ago
      ::Time#months_since
      ::Time#next_day
      ::Time#next_month
      ::Time#next_occurring
      ::Time#next_quarter
      ::Time#next_week
      ::Time#next_year
      ::Time#noon
      ::Time#on_weekday?
      ::Time#on_weekend?
      ::Time#prev_day
      ::Time#prev_month
      ::Time#prev_occurring
      ::Time#prev_quarter
      ::Time#prev_week
      ::Time#prev_year
      ::Time#quarter
      ::Time#seconds_since_midnight
      ::Time#seconds_until_end_of_day
      ::Time#since
      ::Time#sunday
      ::Time#tomorrow
      ::Time#weeks_ago
      ::Time#weeks_since
      ::Time#years_ago
      ::Time#years_since
      ::Time#yesterday
      ::Time.current
      ::Time.zone
      ::Time.zone_default
    CALLS
  end

  # A method a def of the library makes for each of the app's values is a
  # template filled with the value the facts hold, and is typed where the
  # app's method is one that def made, and nowhere a file of the app
  # writes the variable it keeps its value in.
  def test_a_made_method_is_typed_where_the_def_that_was_checked_made_it
    frame = ->(here) { ["sigfactory has a type for it, and here #{here}, so it stays untyped"] }
    template = MEMBER.with(name: "controller_%{scope}", type: "() -> ::%{model}", generator: "#{OWNER}.make@0", expands: "paths", reaches: "@controller_%{scope}")
    made = C::Contract.new(name: "paths", premises: [PREMISE], typed: [template], guards: [], assumed: ["each path is a String"])
    values = { "paths" => [{ "scope" => "path", "model" => "String" }] }
    held = { defined_as: "generated", defined_by: "#{OWNER}.make@0" }
    with = ->(found = held, expansions = values) { facts(held: found).with(expansions: expansions) }
    assert_equal plain.sub(UNTYPED, TYPED), written(with.(), [made]).fetch(FILE)
    assert_empty reasons(with.(), [made])
    assert_equal [["#{OWNER}#controller_path", "each path is a String"]], Sigfactory::Signatures.assumed(with.(), Shop.declarations, Shop.outlines, [made])
    # Another def made it, or a def of its own is there.
    [{ defined_as: "generated", defined_by: "#{OWNER}.other@0" }, { defined_as: "def", defined_by: nil }].each do |found|
      assert_equal plain, written(with.(found), [made]).fetch(FILE), found.inspect
      assert_equal frame.("it is not made by #{OWNER}.make of actionpack/#{PATH}, which the type was checked for"), reasons(with.(found), [made])
    end
    # A value the app did not give fills nothing.
    assert_equal plain, written(with.(held, { "paths" => [{ "scope" => "name", "model" => "String" }] }), [made]).fetch(FILE)
    assert_equal plain, written(with.(held, nil), [made]).fetch(FILE)
    # A model no signature knows is no type.
    unknown = { "paths" => [{ "scope" => "path", "model" => "Nowhere" }] }
    assert_equal frame.("its type names Nowhere, which no signature the app reads declares"), reasons(with.(held, unknown), [made])
    # A write of the app's to the variable it keeps its value in.
    app = { "@controller_path" => "app/controllers/orders_controller.rb" }
    untyped = Sigfactory::Signatures.untyped(with.(), Shop.declarations, Shop.outlines, [made], written: app).select { |owner, entry| owner == OWNER && entry.subject == "method controller_path" }
    assert_equal [["sigfactory has a type for it as a method that reads @controller_path, and a file of the app writes @controller_path (app/controllers/orders_controller.rb), so it stays untyped",
                   "leave @controller_path to actionpack, or declare controller_path on the app's class in the app's own signature files if you know its type there"]],
                 untyped.map { [_2.reason, _2.fix] }
  end

  # A partial member types only the calls that name its value: the
  # overloads of every value join, in the order of their text, and the
  # untyped overload of the method's shape comes last. A value whose type
  # does not hold drops its own overload alone.
  def test_partial_members_join_their_overloads_before_the_untyped_one
    template = MEMBER.with(name: "controller_%{scope}", type: "(%{names}) -> ::%{model}", generator: "#{OWNER}.make@0", expands: "paths", partial: true)
    made = C::Contract.new(name: "paths", premises: [PREMISE], typed: [template], guards: [], assumed: [])
    held = facts(held: { defined_as: "generated", defined_by: "#{OWNER}.make@0" })
    value = ->(names, model) { { "scope" => "path", "names" => names, "model" => model } }
    both = held.with(expansions: { "paths" => [value.(":spool", "String"), value.(":count", "Integer")] })
    joined = "  def controller_path: (:count) -> ::Integer | (:spool) -> ::String | () ?{ (untyped) -> untyped } -> untyped\n"
    assert_equal plain.sub(UNTYPED, joined), written(both, [made]).fetch(FILE)
    assert_empty reasons(both, [made])
    one = held.with(expansions: { "paths" => [value.(":spool", "String"), value.(":count", "Nowhere")] })
    assert_equal plain.sub(UNTYPED, "  def controller_path: (:spool) -> ::String | () ?{ (untyped) -> untyped } -> untyped\n"), written(one, [made]).fetch(FILE)
    assert_empty reasons(one, [made])
    none = held.with(expansions: { "paths" => [value.(":count", "Nowhere")] })
    assert_equal plain, written(none, [made]).fetch(FILE)
    assert_equal ["sigfactory has a type for it, and here its type names Nowhere, which no signature the app reads declares, so it stays untyped"], reasons(none, [made])
  end

  # A member whose type reads through a method another member types holds
  # only while that one holds: when the other stays untyped, so does it,
  # and it says which one it read through. The pair is invented.
  def test_a_member_that_reads_through_another_falls_with_it
    key = "#{OWNER}#inspect@0"
    shown = C::Member.new(owner: OWNER, name: "inspect", gem: "actionpack", path: PATH, shape: "()", type: "() -> ::String", defined_by: nil, statement: nil,
                          reads: nil, reaches: nil, writers: [], generator: nil, expands: nil, by: ["#{OWNER}#inspect", "#{OWNER}#controller_path"])
    inspected = C::Contract.new(name: "actionpack/inspected", premises: [C::Premise.new(gem: "actionpack", path: PATH, key: key, bodies: %w[cc])],
                                typed: [shown], guards: [], assumed: [])
    with = lambda do |path_digest|
      base = facts(body: { digest: path_digest })
      base.with(bodies: base.bodies + [base.bodies.first.with(key: key, digest: "cc")],
                typed_methods: base.typed_methods + [base.typed_methods.first.with(name: "inspect")])
    end
    shown_typed = "  def inspect: () -> ::String\n"
    shown_untyped = "  def inspect: () ?{ (untyped) -> untyped } -> untyped\n"
    assert_equal plain.sub(UNTYPED, TYPED).sub(shown_untyped, shown_typed), written(with.("aa"), [PATHS, inspected]).fetch(FILE)
    # controller_path loses its premise, and inspect falls with it.
    assert_equal plain, written(with.("bb"), [PATHS, inspected]).fetch(FILE)
    untyped = Sigfactory::Signatures.untyped(with.("bb"), Shop.declarations, Shop.outlines, [PATHS, inspected]).select { |owner, entry| owner == OWNER && entry.subject == "method inspect" }
    assert_equal [["its type reads through `#{OWNER}#controller_path`, which stays untyped here, so it does not hold either",
                   "give `#{OWNER}#controller_path` its type, and this one follows"]], untyped.map { [_2.reason, _2.fix] }
    # The order of the contracts does not decide it.
    assert_equal plain, written(with.("bb"), [inspected, PATHS]).fetch(FILE)
  end

  # String#in? runs Object's def, which the booted app says of the class the
  # member calls it on (core:). Another class that answers in? itself takes
  # the type of Object#in? away, and nothing from the member.
  def test_a_member_keeps_its_type_where_the_app_said_what_runs_on_the_class_it_calls
    asked = MEMBER.with(owner: "Object", name: "in?")
    member = MEMBER.with(name: "local?", by: ["#{OWNER}#local?", "Object#in?"])
    assert_equal [[member, asked]], C.withdrawn([member], [asked, member])
    assert_equal [], C.withdrawn([member.with(core: ["String#in?"])], [asked, member])
    # A name that ends the same is another method, and so is one of a class itself.
    assert_equal [[member, asked]], C.withdrawn([member.with(core: ["String#built_in?"])], [asked, member]).map { [_1.with(core: []), _2] }
    own = asked.with(owner: "Object::<<self")
    held = member.with(by: [own.method_name], core: ["String#in?"])
    assert_equal [[held, own]], C.withdrawn([held], [own, held])
  end
end
