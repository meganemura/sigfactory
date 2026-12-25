# frozen_string_literal: true

require "test_helper"

# exe/sigfactory in a copy of the shop whose facts are fresh, so a
# command here boots the app only where the test takes them away or changes
# what they were read from.
class CLITest < Minitest::Test
  def in_copy
    Dir.mktmpdir { yield Shop.copy(_1) }
  end

  def test_roots_count_each_call_in_the_receiver_chain_once
    # A new file under app/ makes the facts stale, so untyped boots the
    # copy. A copy with no database boots to no models, and that boot
    # must not replace the facts this count reads.
    Dir.mktmpdir do |tmp|
      dir = Shop.copy(tmp, database: true)
      File.write(File.join(dir, "app/parcel.rb"), "class Parcel\n  def label(box)\n    box.wrap.print\n  end\nend\n")
      File.write(File.join(dir, "sig/parcel.rbs"), "class Parcel\n  def label: (untyped) -> untyped\nend\n")
      status, out, err = Shop.sigfactory(dir, "untyped", "--roots", "--json")
      assert_equal 0, status, err
      assert_includes err, "first untyped receiver"
      rows = out.lines.map { JSON.parse(_1) }
      row = rows.find { _1["root"].include?("Parcel") }
      assert_equal 2, row.fetch("count")
      assert_includes row.fetch("fix"), "sig/"
    end
  end

  # What git holds of the signatures, which a frozen check never changes.
  def signatures(dir) = Dir.glob("sig/sigfactory/**/*.rbs", base: dir).to_h { [_1, File.binread(File.join(dir, _1))] }

  # What a run makes again, and git leaves out of a new app.
  def without_facts(dir)
    FileUtils.rm_r(Dir.glob("{facts.json,facts,results.json,.gitattributes}", File::FNM_DOTMATCH, base: File.join(dir, ".sigfactory")).map { File.join(dir, ".sigfactory", _1) })
  end

  def refused(path) = "sigfactory: #{path} is not what sigfactory rbs writes here (Ruby #{Sigfactory::Inputs::RUBY}, RAILS_ENV development); run sigfactory rbs and commit sig/sigfactory/\n"

  # A fresh clone holds no facts, and says the same as one that has them.
  def test_check_frozen_reads_the_app_again_where_there_are_no_facts
    Shop.require!(self)
    Shop.ruby!(self)
    in_copy do |dir|
      with = Shop.sigfactory(dir, "check", "--frozen", "--no-baseline")
      without_facts(dir)
      before = signatures(dir)
      assert_equal with, Shop.sigfactory(dir, "check", "--frozen", "--no-baseline")
      assert_equal before, signatures(dir)
      assert_equal Sigfactory::Workspace::IGNORED, File.read(File.join(dir, ".sigfactory/.gitignore"))
      assert File.exist?(File.join(dir, ".sigfactory/facts.json"))
    end
  end

  # The rounds write their steps into sig/sigfactory/ for the checker to
  # read. A frozen check leaves the files as they were, also where the
  # rounds come out otherwise.
  def test_check_frozen_runs_the_rounds_and_changes_no_signature
    Shop.require!(self)
    Dir.mktmpdir do |tmp|
      dir = Shop.copy(tmp, database: true)
      # The app is asked with the switch in mind, so it is read once.
      File.write(File.join(dir, "config/sigfactory.rb"), "\nSigfactory.infer_types = true\nFile.write(Rails.root.join(\"tmp/reads\"), \"x\", mode: \"a\")\n", mode: "a")
      FileUtils.mkdir_p(File.join(dir, "tmp"))
      before = signatures(dir)
      status, out, err = Shop.sigfactory(dir, "check", "--frozen")
      assert_equal [2, ""], [status, out], err
      assert_equal "x", File.read(File.join(dir, "tmp/reads"))
      assert_match(/\Asigfactory: sig\/sigfactory\/\S+\.rbs is not what sigfactory rbs writes here /, err)
      assert_equal before, signatures(dir)

      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      with = Shop.sigfactory(dir, "check", "--frozen", "--no-baseline")
      before = signatures(dir)
      FileUtils.rm(File.join(dir, ".sigfactory/results.json"))
      assert_equal with, Shop.sigfactory(dir, "check", "--frozen", "--no-baseline")
      assert_equal before, signatures(dir)
    end
  end

  def test_check_frozen_fails_when_a_model_gained_a_method
    Shop.require!(self)
    Dir.mktmpdir do |tmp|
      dir = Shop.copy(tmp, database: true)
      File.write(File.join(dir, "app/models/refund_note.rb"), "class RefundNote\n  def text = 1\nend\n")
      before = signatures(dir)
      status, out, err = Shop.sigfactory(dir, "check", "--frozen")
      assert_equal [2, ""], [status, out], err
      assert_match(/ is not what sigfactory rbs writes here /, err)
      assert_equal before, signatures(dir)
    end
  end

  def test_check_frozen_fails_when_a_signature_was_edited_by_hand
    in_copy do |dir|
      File.write(File.join(dir, "sig/sigfactory/order.rbs"), "\n", mode: "a")
      assert_equal [2, "", refused("sig/sigfactory/order.rbs")], Shop.sigfactory(dir, "check", "--frozen")
    end
  end

  # A comment in one of the app's own signature files changes nothing that
  # sigfactory writes, so there is nothing to commit.
  def test_check_frozen_passes_a_change_that_leaves_the_signatures_as_they_are
    in_copy do |dir|
      with = Shop.sigfactory(dir, "check", "--frozen", "--no-baseline")
      File.write(File.join(dir, "sig/order.rbs"), "\n", mode: "a")
      assert_equal with, Shop.sigfactory(dir, "check", "--frozen", "--no-baseline")
    end
  end

  # A signature file's findings go among what Steep says of the same file,
  # by line. The copy cannot boot, and needs not: the facts answer every
  # name the file declares.
  def test_check_puts_what_the_app_denies_among_steeps_diagnostics_by_line
    in_copy do |dir|
      FileUtils.rm(File.join(dir, "bin/rails"))
      signature = File.join(dir, "sig/checkout.rbs")
      public_initialize = File.read(signature).sub("  def initialize:", "  public def initialize:")
      denied = "sig/checkout.rbs:4:2: [error] The signature declares Checkout#initialize public, but the app's Checkout#initialize is private\n"
      File.write(signature, public_initialize.sub("-> Order\n", "-> Nope\n"))
      assert_equal [1, "#{denied}sig/checkout.rbs:5:60: [error] Cannot find type `Nope`\n", "2 diagnostics\n"],
                   Shop.sigfactory(dir, "check", "--no-baseline", "sig/checkout.rbs")
      File.write(signature, public_initialize.sub("  @customer: Customer\n", "  def largest: () -> Nope\n").sub("  def largest: () -> Money?\n", ""))
      assert_equal [1, "sig/checkout.rbs:2:21: [error] Cannot find type `Nope`\n#{denied}", "2 diagnostics\n"],
                   Shop.sigfactory(dir, "check", "--no-baseline", "sig/checkout.rbs")
    end
  end

  # What a signature file that does not parse declares cannot be known, so
  # sigfactory writes nothing rather than declare a member twice.
  # A folder reports what each of its files would, and a path where nothing
  # is stops the command, so neither reads as a clean file.
  def test_a_path_names_a_file_a_folder_or_nothing
    Shop.require!(self)
    Dir.mktmpdir do |tmp|
      dir = Shop.copy(tmp, database: true)
      Probe.write(dir, "app/models/scope_probe.rb", "class ScopeProbe\n  def title = 1.no_such_method\nend\n")
      Probe.write(dir, "NOTES.md", "Notes.\n")
      found = "app/models/scope_probe.rb:2"
      %w[app/models/scope_probe.rb app/models app/models/ ./app/models .].each do |path|
        status, out, err = Shop.sigfactory(dir, "check", "--no-baseline", path)
        assert_equal 1, status, err
        assert_includes out, found, path
      end
      status, out, = Shop.sigfactory(dir, "check", "--no-baseline", "app/services")
      refute_includes out, found, status

      %w[check unchecked assumed stats].each do |command|
        status, out, err = Shop.sigfactory(dir, command, "app/models/missing.rb")
        assert_equal [2, ""], [status, out], command
        assert_includes err, "sigfactory: app/models/missing.rb: no such file or folder\n"
      end

      # A hook hands over every file of a commit.
      status, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "NOTES.md")
      assert_equal 0, status, err
      refute_includes out, found
      assert_includes err, "sigfactory: NOTES.md: the check reads no file here\n"
    end
  end

  def test_rbs_stops_on_an_app_signature_file_that_does_not_parse
    in_copy do |dir|
      File.write(File.join(dir, "sig/order.rbs"), "class Order\n  def summary: () ->\nend\n")
      FileUtils.rm(File.join(dir, "sig/sigfactory/order.rbs"))
      status, out, err = Shop.sigfactory(dir, "rbs")
      assert_equal [1, ""], [status, out]
      assert_match(%r{\Asigfactory: sig/order\.rbs does not parse: sig/order\.rbs:3:0\.\.\.3:3: Syntax error: }, err)
      refute File.exist?(File.join(dir, "sig/sigfactory/order.rbs"))
    end
  end

  def test_rbs_writes_only_what_is_missing
    in_copy do |dir|
      assert_equal [0, "", ""], Shop.sigfactory(dir, "rbs")
      FileUtils.rm(File.join(dir, "sig/sigfactory/gift_coupon.rbs"))
      File.write(File.join(dir, "sig/sigfactory/refund.rbs"), "")
      assert_equal [0, "wrote sig/sigfactory/gift_coupon.rbs\nremoved sig/sigfactory/refund.rbs\n", ""], Shop.sigfactory(dir, "rbs")
      assert_equal [0, "", ""], Shop.sigfactory(dir, "rbs")
    end
  end

  # The cache names library files by their place on this machine, so it
  # stays out of the app's history even though .sigfactory/ is committed.
  def test_rbs_keeps_its_library_cache_out_of_the_apps_history
    in_copy do |dir|
      system("git", "init", "--quiet", dir, exception: true)
      assert_equal [0, "", ""], Shop.sigfactory(dir, "rbs")
      assert File.file?(File.join(dir, ".sigfactory/cache/declarations.json"))
      listed, = Open3.capture2("git", "status", "--porcelain", "--untracked-files=all", chdir: dir)
      assert_includes listed, "sig/sigfactory/order.rbs"
      refute_includes listed, ".sigfactory/cache/"
    end
  end

  # With no collection, no signature declares a class of Rails. The shop's
  # own entries come first, and the classes of each gem are counted after
  # them, and a reason that holds many entries is printed once, unless
  # --all asks for each.
  def test_untyped_lists_the_shops_own_entries_and_counts_the_classes_no_signature_declares
    Shop.ruby!(self)
    in_copy do |dir|
      status, out, err = Shop.sigfactory(dir, "untyped")
      assert_equal [0, ""], [status, err]
      assert_equal 97, out.lines.count { !_1.start_with?("  ") }
      refute_includes out, "ActiveRecord::Base methods:"
      assert_includes out, "Tracking::Carrier methods: the signatures the app reads do not declare Tracking::Carrier, so sigfactory writes its methods untyped, as the booted app reports them\n  fix: declare it in a signature file under sig/\n"
      assert out.end_with?(<<~TEXT), out
        activesupport: 65 classes and modules that no signature the app reads declares, written untyped as the booted app reports them
        factory_bot: 10 classes and modules that no signature the app reads declares, written untyped as the booted app reports them
        globalid: 2 classes and modules that no signature the app reads declares, written untyped as the booted app reports them
        loofah: 2 classes and modules that no signature the app reads declares, written untyped as the booted app reports them
        mail: 2 classes and modules that no signature the app reads declares, written untyped as the booted app reports them
        rack: 7 classes and modules that no signature the app reads declares, written untyped as the booted app reports them
        rack-session: 3 classes and modules that no signature the app reads declares, written untyped as the booted app reports them
        rails-html-sanitizer: 20 classes and modules that no signature the app reads declares, written untyped as the booted app reports them
        railties: 11 classes and modules that no signature the app reads declares, written untyped as the booted app reports them
        sqlite3: 3 classes and modules that no signature the app reads declares, written untyped as the booted app reports them
          sigfactory has no type of its own for them yet; sigfactory untyped --all lists each
      TEXT

      status, all, = Shop.sigfactory(dir, "untyped", "--all")
      assert_equal 0, status
      assert_equal 690, all.lines.count { !_1.start_with?("  ") }
      assert_includes all, "ActiveRecord::Base methods: the signatures the app reads do not declare ActiveRecord::Base, so sigfactory writes its methods untyped, as the booted app reports them (it comes from activerecord)\n"
      refute_includes all, "sigfactory untyped --all lists each"
      refute_match(/ReceiptMailer what its actions return/, out)
      assert_includes out, <<~TEXT
        Comment association commentable: a polymorphic association can hold a record of any model
        Comment delegate_missing_to commentable: the target is not an association to one model, so sigfactory cannot know the methods the model hands it and checks no call to one
          fix: declare the methods Comment hands to commentable in a signature file under sig/
        Comment method destroy: sigfactory has a type for it, and app/models/comment.rb:7 may give destroy another body or value on one object or while the app runs, so it stays untyped
          fix: give that object another name to answer, or declare destroy on Comment in the app's own signature files if you know its type there
        Comment method destroy!: its type reads through `Comment#destroy`, which stays untyped here, so it does not hold either
          fix: give `Comment#destroy` its type, and this one follows
        Comment::ActiveRecord_AssociationRelation methods in_batches: a shipped contract types them on Comment::ActiveRecord_Relation, and no contract has read the association relation's answers, which load its records with a def of its own (exec_queries), so they stay untyped
        Coupon attribute code: UpcaseString is a type sigfactory does not know
          fix: add to config/sigfactory.rb: Sigfactory.attribute_type "UpcaseString", reads: <class a read returns>, writes: [<classes an assignment accepts>]
        Coupon::ActiveRecord_AssociationRelation methods in_batches: a shipped contract types them on Coupon::ActiveRecord_Relation, and no contract has read the association relation's answers, which load its records with a def of its own (exec_queries), so they stay untyped
        Customer attribute preferences: a JSON column has no declared shape
          fix: give the attribute a type class of its own (attribute :preferences, YourType.new), then declare it in config/sigfactory.rb
        Customer attribute settings: a serialized column holds whatever its coder loads
        Customer store accessor theme: the store settings declares no type for its keys
      TEXT
    end
  end

  # The shop with a collection: the Rails signatures declare the classes,
  # and the list is what they leave out.
  def test_untyped_lists_each_entry_with_its_fix
    Shop.ruby!(self)
    Shop::Collection.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, collection: true)
      status, out, err = Shop.sigfactory(dir, "untyped")
      assert_equal [0, ""], [status, err]
      assert_equal <<~TEXT, out
        AbstractController::Base library methods: the library defines 3 methods on the class that its signature does not declare, so sigfactory writes them untyped, as the booted app reports them
          fix: add the missing methods to the library's signature
        ActionCable::Channel::Base library methods: the library defines 6 methods on the class that its signature does not declare, so sigfactory writes them untyped, as the booted app reports them
          fix: add the missing methods to the library's signature
        ActionCable::Connection::Base library methods: the library defines 6 methods on the class that its signature does not declare, so sigfactory writes them untyped, as the booted app reports them
          fix: add the missing methods to the library's signature
        ActionController::Base::HelperMethods method cookies: its type reads through `ActionController::Cookies#cookies`, which stays untyped here, so it does not hold either
          fix: give `ActionController::Cookies#cookies` its type, and this one follows
        ActionMailer::Base library methods: the library defines 86 methods on the class that its signature does not declare, so sigfactory writes them untyped, as the booted app reports them
          fix: add the missing methods to the library's signature
        ActionMailer::TrackedDelivery methods: the signatures the app reads do not declare ActionMailer::TrackedDelivery, so sigfactory writes its methods untyped, as the booted app reports them
          fix: declare it in a signature file under sig/
        ActionMailer::TrackedDelivery::ClassMethods methods: the signatures the app reads do not declare ActionMailer::TrackedDelivery::ClassMethods, so sigfactory writes its methods untyped, as the booted app reports them
          fix: declare it in a signature file under sig/
        ActionView::Base library methods: the library defines 42 methods on the class that its signature does not declare, so sigfactory writes them untyped, as the booted app reports them
          fix: add the missing methods to the library's signature
        ActiveModel::Errors method full_messages: sigfactory types it only while ActiveModel::Errors#full_messages of activemodel is the method it checked, and here DistinctMessages is prepended and answers first, so it stays untyped
          fix: leave ActiveModel::Errors#full_messages to activemodel, or declare this method in the app's own signature files if you know its type there
        ActiveModel::Errors method count_text: the app defines it on a library class, and sigfactory writes what the app defines untyped
        ActiveRecord::Base library methods: the library defines 34 methods on the class that its signature does not declare, so sigfactory writes them untyped, as the booted app reports them
          fix: add the missing methods to the library's signature
        ActiveSupport::CurrentAttributes library methods: the library defines 9 methods on the class that its signature does not declare, so sigfactory writes them untyped, as the booted app reports them
          fix: add the missing methods to the library's signature
        Array method compact_blank: activesupport's compact_blank has a type only where nothing answers compact_blank ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of compact_blank), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare compact_blank on the app's class in the app's own signature files if you know its type there
        Array method to_sentence: activesupport's to_sentence has a type only where nothing answers to_sentence ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of to_sentence), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare to_sentence on the app's class in the app's own signature files if you know its type there
        CGI::EscapeExt added methods: libraries add methods to Ruby's module, and no signature declares 5 of them, so sigfactory writes them untyped, as the booted app reports them
          fix: declare a method in one of the app's signature files to give it a type
        Comment association commentable: a polymorphic association can hold a record of any model
        Comment delegate_missing_to commentable: the target is not an association to one model, so sigfactory cannot know the methods the model hands it and checks no call to one
          fix: declare the methods Comment hands to commentable in a signature file under sig/
        Comment method destroy: sigfactory has a type for it, and app/models/comment.rb:7 may give destroy another body or value on one object or while the app runs, so it stays untyped
          fix: give that object another name to answer, or declare destroy on Comment in the app's own signature files if you know its type there
        Comment method destroy!: its type reads through `Comment#destroy`, which stays untyped here, so it does not hold either
          fix: give `Comment#destroy` its type, and this one follows
        Comment::ActiveRecord_AssociationRelation methods in_batches: a shipped contract types them on Comment::ActiveRecord_Relation, and no contract has read the association relation's answers, which load its records with a def of its own (exec_queries), so they stay untyped
        Coupon attribute code: UpcaseString is a type sigfactory does not know
          fix: add to config/sigfactory.rb: Sigfactory.attribute_type "UpcaseString", reads: <class a read returns>, writes: [<classes an assignment accepts>]
        Coupon::ActiveRecord_AssociationRelation methods in_batches: a shipped contract types them on Coupon::ActiveRecord_Relation, and no contract has read the association relation's answers, which load its records with a def of its own (exec_queries), so they stay untyped
        Customer attribute preferences: a JSON column has no declared shape
          fix: give the attribute a type class of its own (attribute :preferences, YourType.new), then declare it in config/sigfactory.rb
        Customer attribute settings: a serialized column holds whatever its coder loads
        Customer store accessor theme: the store settings declares no type for its keys
        Customer::ActiveRecord_AssociationRelation methods in_batches: a shipped contract types them on Customer::ActiveRecord_Relation, and no contract has read the association relation's answers, which load its records with a def of its own (exec_queries), so they stay untyped
        Date method all_day: activesupport's all_day has a type only where nothing answers all_day ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of all_day), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare all_day on the app's class in the app's own signature files if you know its type there
        Date method all_month: activesupport's all_month has a type only where nothing answers all_month ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of all_month), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare all_month on the app's class in the app's own signature files if you know its type there
        Date method all_quarter: activesupport's all_quarter has a type only where nothing answers all_quarter ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of all_quarter), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare all_quarter on the app's class in the app's own signature files if you know its type there
        Date method all_week: activesupport's all_week has a type only where nothing answers all_week ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of all_week), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare all_week on the app's class in the app's own signature files if you know its type there
        Date method all_year: activesupport's all_year has a type only where nothing answers all_year ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of all_year), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare all_year on the app's class in the app's own signature files if you know its type there
        Date method at_beginning_of_month: activesupport's at_beginning_of_month has a type only where nothing answers at_beginning_of_month ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of at_beginning_of_month), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare at_beginning_of_month on the app's class in the app's own signature files if you know its type there
        Date method at_beginning_of_quarter: activesupport's at_beginning_of_quarter has a type only where nothing answers at_beginning_of_quarter ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of at_beginning_of_quarter), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare at_beginning_of_quarter on the app's class in the app's own signature files if you know its type there
        Date method at_beginning_of_week: activesupport's at_beginning_of_week has a type only where nothing answers at_beginning_of_week ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of at_beginning_of_week), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare at_beginning_of_week on the app's class in the app's own signature files if you know its type there
        Date method at_beginning_of_year: activesupport's at_beginning_of_year has a type only where nothing answers at_beginning_of_year ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of at_beginning_of_year), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare at_beginning_of_year on the app's class in the app's own signature files if you know its type there
        Date method at_end_of_month: activesupport's at_end_of_month has a type only where nothing answers at_end_of_month ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of at_end_of_month), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare at_end_of_month on the app's class in the app's own signature files if you know its type there
        Date method at_end_of_quarter: activesupport's at_end_of_quarter has a type only where nothing answers at_end_of_quarter ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of at_end_of_quarter), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare at_end_of_quarter on the app's class in the app's own signature files if you know its type there
        Date method at_end_of_week: activesupport's at_end_of_week has a type only where nothing answers at_end_of_week ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of at_end_of_week), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare at_end_of_week on the app's class in the app's own signature files if you know its type there
        Date method at_end_of_year: activesupport's at_end_of_year has a type only where nothing answers at_end_of_year ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of at_end_of_year), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare at_end_of_year on the app's class in the app's own signature files if you know its type there
        Date method beginning_of_month: activesupport's beginning_of_month has a type only where nothing answers beginning_of_month ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of beginning_of_month), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare beginning_of_month on the app's class in the app's own signature files if you know its type there
        Date method beginning_of_quarter: activesupport's beginning_of_quarter has a type only where nothing answers beginning_of_quarter ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of beginning_of_quarter), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare beginning_of_quarter on the app's class in the app's own signature files if you know its type there
        Date method beginning_of_week: activesupport's beginning_of_week has a type only where nothing answers beginning_of_week ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of beginning_of_week), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare beginning_of_week on the app's class in the app's own signature files if you know its type there
        Date method beginning_of_year: activesupport's beginning_of_year has a type only where nothing answers beginning_of_year ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of beginning_of_year), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare beginning_of_year on the app's class in the app's own signature files if you know its type there
        Date method days_ago: activesupport's days_ago has a type only where nothing answers days_ago ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of days_ago), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare days_ago on the app's class in the app's own signature files if you know its type there
        Date method days_since: activesupport's days_since has a type only where nothing answers days_since ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of days_since), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare days_since on the app's class in the app's own signature files if you know its type there
        Date method end_of_month: activesupport's end_of_month has a type only where nothing answers end_of_month ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of end_of_month), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare end_of_month on the app's class in the app's own signature files if you know its type there
        Date method end_of_quarter: activesupport's end_of_quarter has a type only where nothing answers end_of_quarter ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of end_of_quarter), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare end_of_quarter on the app's class in the app's own signature files if you know its type there
        Date method end_of_week: activesupport's end_of_week has a type only where nothing answers end_of_week ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of end_of_week), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare end_of_week on the app's class in the app's own signature files if you know its type there
        Date method end_of_year: activesupport's end_of_year has a type only where nothing answers end_of_year ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of end_of_year), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare end_of_year on the app's class in the app's own signature files if you know its type there
        Date method last_month: activesupport's last_month has a type only where nothing answers last_month ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of last_month), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare last_month on the app's class in the app's own signature files if you know its type there
        Date method last_quarter: activesupport's last_quarter has a type only where nothing answers last_quarter ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of last_quarter), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare last_quarter on the app's class in the app's own signature files if you know its type there
        Date method last_week: activesupport's last_week has a type only where nothing answers last_week ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of last_week), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare last_week on the app's class in the app's own signature files if you know its type there
        Date method last_weekday: activesupport's last_weekday has a type only where nothing answers last_weekday ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of last_weekday), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare last_weekday on the app's class in the app's own signature files if you know its type there
        Date method last_year: activesupport's last_year has a type only where nothing answers last_year ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of last_year), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare last_year on the app's class in the app's own signature files if you know its type there
        Date method monday: activesupport's monday has a type only where nothing answers monday ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of monday), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare monday on the app's class in the app's own signature files if you know its type there
        Date method months_ago: activesupport's months_ago has a type only where nothing answers months_ago ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of months_ago), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare months_ago on the app's class in the app's own signature files if you know its type there
        Date method months_since: activesupport's months_since has a type only where nothing answers months_since ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of months_since), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare months_since on the app's class in the app's own signature files if you know its type there
        Date method next_occurring: activesupport's next_occurring has a type only where nothing answers next_occurring ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of next_occurring), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare next_occurring on the app's class in the app's own signature files if you know its type there
        Date method next_quarter: activesupport's next_quarter has a type only where nothing answers next_quarter ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of next_quarter), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare next_quarter on the app's class in the app's own signature files if you know its type there
        Date method next_week: activesupport's next_week has a type only where nothing answers next_week ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of next_week), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare next_week on the app's class in the app's own signature files if you know its type there
        Date method next_weekday: activesupport's next_weekday has a type only where nothing answers next_weekday ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of next_weekday), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare next_weekday on the app's class in the app's own signature files if you know its type there
        Date method on_weekday?: activesupport's on_weekday? has a type only where nothing answers on_weekday? ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of on_weekday?), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare on_weekday? on the app's class in the app's own signature files if you know its type there
        Date method on_weekend?: activesupport's on_weekend? has a type only where nothing answers on_weekend? ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of on_weekend?), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare on_weekend? on the app's class in the app's own signature files if you know its type there
        Date method prev_occurring: activesupport's prev_occurring has a type only where nothing answers prev_occurring ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of prev_occurring), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare prev_occurring on the app's class in the app's own signature files if you know its type there
        Date method prev_quarter: activesupport's prev_quarter has a type only where nothing answers prev_quarter ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of prev_quarter), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare prev_quarter on the app's class in the app's own signature files if you know its type there
        Date method prev_week: activesupport's prev_week has a type only where nothing answers prev_week ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of prev_week), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare prev_week on the app's class in the app's own signature files if you know its type there
        Date method prev_weekday: activesupport's prev_weekday has a type only where nothing answers prev_weekday ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of prev_weekday), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare prev_weekday on the app's class in the app's own signature files if you know its type there
        Date method quarter: activesupport's quarter has a type only where nothing answers quarter ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of quarter), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare quarter on the app's class in the app's own signature files if you know its type there
        Date method sunday: activesupport's sunday has a type only where nothing answers sunday ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of sunday), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare sunday on the app's class in the app's own signature files if you know its type there
        Date method tomorrow: activesupport's tomorrow has a type only where nothing answers tomorrow ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of tomorrow), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare tomorrow on the app's class in the app's own signature files if you know its type there
        Date method weeks_ago: activesupport's weeks_ago has a type only where nothing answers weeks_ago ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of weeks_ago), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare weeks_ago on the app's class in the app's own signature files if you know its type there
        Date method weeks_since: activesupport's weeks_since has a type only where nothing answers weeks_since ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of weeks_since), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare weeks_since on the app's class in the app's own signature files if you know its type there
        Date method years_ago: activesupport's years_ago has a type only where nothing answers years_ago ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of years_ago), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare years_ago on the app's class in the app's own signature files if you know its type there
        Date method years_since: activesupport's years_since has a type only where nothing answers years_since ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of years_since), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare years_since on the app's class in the app's own signature files if you know its type there
        Date method yesterday: activesupport's yesterday has a type only where nothing answers yesterday ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of yesterday), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare yesterday on the app's class in the app's own signature files if you know its type there
        Date method self.current: activesupport's current has a type only where nothing answers current ahead of the method it read after the app booted, and app/services/overrides/blank_errors_override.rb:11 may (a module mixed in where the boot does not run it, or a definition of current), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare current on the app's class in the app's own signature files if you know its type there
        Date method self.tomorrow: activesupport's tomorrow has a type only where nothing answers tomorrow ahead of the method it read after the app booted, and app/services/overrides/blank_errors_override.rb:11 may (a module mixed in where the boot does not run it, or a definition of tomorrow), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare tomorrow on the app's class in the app's own signature files if you know its type there
        Date method self.yesterday: activesupport's yesterday has a type only where nothing answers yesterday ahead of the method it read after the app booted, and app/services/overrides/blank_errors_override.rb:11 may (a module mixed in where the boot does not run it, or a definition of yesterday), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare yesterday on the app's class in the app's own signature files if you know its type there
        DateTime method self.current: activesupport's current has a type only where nothing answers current ahead of the method it read after the app booted, and app/services/overrides/blank_errors_override.rb:11 may (a module mixed in where the boot does not run it, or a definition of current), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare current on the app's class in the app's own signature files if you know its type there
        Fiber added methods: libraries add methods to Ruby's class, and no signature declares 2 of them, so sigfactory writes them untyped, as the booted app reports them
          fix: declare a method in one of the app's signature files to give it a type
        GiftCoupon attribute code: UpcaseString is a type sigfactory does not know
          fix: add to config/sigfactory.rb: Sigfactory.attribute_type "UpcaseString", reads: <class a read returns>, writes: [<classes an assignment accepts>]
        GiftCoupon::ActiveRecord_AssociationRelation methods in_batches: a shipped contract types them on GiftCoupon::ActiveRecord_Relation, and no contract has read the association relation's answers, which load its records with a def of its own (exec_queries), so they stay untyped
        Hash method compact_blank: activesupport's compact_blank has a type only where nothing answers compact_blank ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of compact_blank), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare compact_blank on the app's class in the app's own signature files if you know its type there
        Integer method month: activesupport's month has a type only where nothing answers month ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of month), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare month on the app's class in the app's own signature files if you know its type there
        Integer method months: activesupport's months has a type only where nothing answers months ahead of the method it read after the app booted, and app/services/overrides/blank_errors_override.rb:11 may (a module mixed in where the boot does not run it, or a definition of months), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare months on the app's class in the app's own signature files if you know its type there
        Integer method year: activesupport's year has a type only where nothing answers year ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of year), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare year on the app's class in the app's own signature files if you know its type there
        Integer method years: activesupport's years has a type only where nothing answers years ahead of the method it read after the app booted, and app/services/overrides/blank_errors_override.rb:11 may (a module mixed in where the boot does not run it, or a definition of years), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare years on the app's class in the app's own signature files if you know its type there
        Kernel added methods: libraries add methods to Ruby's module, and no signature declares 1 of them, so sigfactory writes them untyped, as the booted app reports them
          fix: declare a method in one of the app's signature files to give it a type
        LineItem method destroy: sigfactory has a type for it, and app/models/line_item.rb:10 may give destroy another body or value on one object or while the app runs, so it stays untyped
          fix: give that object another name to answer, or declare destroy on LineItem in the app's own signature files if you know its type there
        LineItem method destroy!: its type reads through `LineItem#destroy`, which stays untyped here, so it does not hold either
          fix: give `LineItem#destroy` its type, and this one follows
        LineItem method summary: app/services/overrides/error_summary_override.rb:6 may give it another body after the boot, so its arguments and result stay untyped
        LineItem::ActiveRecord_AssociationRelation methods in_batches: a shipped contract types them on LineItem::ActiveRecord_Relation, and no contract has read the association relation's answers, which load its records with a def of its own (exec_queries), so they stay untyped
        Numeric method day: activesupport's day has a type only where nothing answers day ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of day), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare day on the app's class in the app's own signature files if you know its type there
        Numeric method days: activesupport's days has a type only where nothing answers days ahead of the method it read after the app booted, and app/services/overrides/blank_errors_override.rb:11 may (a module mixed in where the boot does not run it, or a definition of days), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare days on the app's class in the app's own signature files if you know its type there
        Numeric method fortnight: activesupport's fortnight has a type only where nothing answers fortnight ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of fortnight), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare fortnight on the app's class in the app's own signature files if you know its type there
        Numeric method fortnights: activesupport's fortnights has a type only where nothing answers fortnights ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of fortnights), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare fortnights on the app's class in the app's own signature files if you know its type there
        Numeric method hour: activesupport's hour has a type only where nothing answers hour ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of hour), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare hour on the app's class in the app's own signature files if you know its type there
        Numeric method hours: activesupport's hours has a type only where nothing answers hours ahead of the method it read after the app booted, and app/services/overrides/blank_errors_override.rb:11 may (a module mixed in where the boot does not run it, or a definition of hours), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare hours on the app's class in the app's own signature files if you know its type there
        Numeric method minute: activesupport's minute has a type only where nothing answers minute ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of minute), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare minute on the app's class in the app's own signature files if you know its type there
        Numeric method minutes: activesupport's minutes has a type only where nothing answers minutes ahead of the method it read after the app booted, and app/services/overrides/blank_errors_override.rb:11 may (a module mixed in where the boot does not run it, or a definition of minutes), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare minutes on the app's class in the app's own signature files if you know its type there
        Numeric method second: activesupport's second has a type only where nothing answers second ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of second), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare second on the app's class in the app's own signature files if you know its type there
        Numeric method seconds: activesupport's seconds has a type only where nothing answers seconds ahead of the method it read after the app booted, and app/services/overrides/blank_errors_override.rb:11 may (a module mixed in where the boot does not run it, or a definition of seconds), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare seconds on the app's class in the app's own signature files if you know its type there
        Numeric method week: activesupport's week has a type only where nothing answers week ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of week), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare week on the app's class in the app's own signature files if you know its type there
        Numeric method weeks: activesupport's weeks has a type only where nothing answers weeks ahead of the method it read after the app booted, and app/services/overrides/blank_errors_override.rb:11 may (a module mixed in where the boot does not run it, or a definition of weeks), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare weeks on the app's class in the app's own signature files if you know its type there
        Object method in?: activesupport's in? has a type only where nothing answers in? ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of in?), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare in? on the app's class in the app's own signature files if you know its type there
        Object method presence: sigfactory has a type for it, and here ActiveSupport::Deprecation::DeprecatedConstantProxy answers the name ahead of Object, so it stays untyped
          fix: declare presence on the app's class in the app's own signature files if you know its type there
        Object method presence_in: sigfactory has a type for it, and here ActiveSupport::OptionMerger answers the name ahead of Object, so it stays untyped
          fix: declare presence_in on the app's class in the app's own signature files if you know its type there
        OpenSSL::Random added methods: libraries add methods to Ruby's module, and no signature declares 1 of them, so sigfactory writes them untyped, as the booted app reports them
          fix: declare a method in one of the app's signature files to give it a type
        Order::ActiveRecord_AssociationRelation methods in_batches: a shipped contract types them on Order::ActiveRecord_Relation, and no contract has read the association relation's answers, which load its records with a def of its own (exec_queries), so they stay untyped
        Rails::Application::Configuration options: Rails answers the options set on the configuration by method_missing, so sigfactory writes each untyped
        Report table reports: neither the schema file nor the database sigfactory could ask has it, so the class answers the query methods untyped and a record answers no column
          fix: create the table with a migration; sigfactory reads the app again when db/schema.rb changes
        Shop methods: the signatures the app reads do not declare Shop, so sigfactory writes its methods untyped, as the booted app reports them
          fix: declare it in a signature file under sig/
        Shop::Application methods: the signatures the app reads do not declare Shop::Application, so sigfactory writes its methods untyped, as the booted app reports them
          fix: declare it in a signature file under sig/
        Shop::Application method routes: railties's routes has a type only where nothing answers routes ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of routes), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare routes on the app's class in the app's own signature files if you know its type there
        String method demodulize: activesupport's demodulize has a type only where nothing answers demodulize ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of demodulize), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare demodulize on the app's class in the app's own signature files if you know its type there
        String method parameterize: activesupport's parameterize has a type only where nothing answers parameterize ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of parameterize), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare parameterize on the app's class in the app's own signature files if you know its type there
        String method remove: activesupport's remove has a type only where nothing answers remove ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of remove), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare remove on the app's class in the app's own signature files if you know its type there
        String method singularize: activesupport's singularize has a type only where nothing answers singularize ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of singularize), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare singularize on the app's class in the app's own signature files if you know its type there
        String method squish: activesupport's squish has a type only where nothing answers squish ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of squish), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare squish on the app's class in the app's own signature files if you know its type there
        String method truncate: activesupport's truncate has a type only where nothing answers truncate ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of truncate), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare truncate on the app's class in the app's own signature files if you know its type there
        String method underscore: activesupport's underscore has a type only where nothing answers underscore ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of underscore), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare underscore on the app's class in the app's own signature files if you know its type there
        String method inquiry: activesupport's inquiry has a type only where nothing answers inquiry ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of inquiry), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare inquiry on the app's class in the app's own signature files if you know its type there
        String added methods: libraries add methods to Ruby's class, and no signature declares 3 of them, so sigfactory writes them untyped, as the booted app reports them
          fix: declare a method in one of the app's signature files to give it a type
        Thread added methods: libraries add methods to Ruby's class, and no signature declares 2 of them, so sigfactory writes them untyped, as the booted app reports them
          fix: declare a method in one of the app's signature files to give it a type
        Time method advance: activesupport's advance has a type only where nothing answers advance ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of advance), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare advance on the app's class in the app's own signature files if you know its type there
        Time method ago: activesupport's ago has a type only where nothing answers ago ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of ago), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare ago on the app's class in the app's own signature files if you know its type there
        Time method all_day: activesupport's all_day has a type only where nothing answers all_day ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of all_day), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare all_day on the app's class in the app's own signature files if you know its type there
        Time method all_month: activesupport's all_month has a type only where nothing answers all_month ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of all_month), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare all_month on the app's class in the app's own signature files if you know its type there
        Time method all_quarter: activesupport's all_quarter has a type only where nothing answers all_quarter ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of all_quarter), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare all_quarter on the app's class in the app's own signature files if you know its type there
        Time method all_week: activesupport's all_week has a type only where nothing answers all_week ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of all_week), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare all_week on the app's class in the app's own signature files if you know its type there
        Time method all_year: activesupport's all_year has a type only where nothing answers all_year ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of all_year), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare all_year on the app's class in the app's own signature files if you know its type there
        Time method at_beginning_of_day: activesupport's at_beginning_of_day has a type only where nothing answers at_beginning_of_day ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of at_beginning_of_day), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare at_beginning_of_day on the app's class in the app's own signature files if you know its type there
        Time method at_beginning_of_hour: activesupport's at_beginning_of_hour has a type only where nothing answers at_beginning_of_hour ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of at_beginning_of_hour), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare at_beginning_of_hour on the app's class in the app's own signature files if you know its type there
        Time method at_beginning_of_minute: activesupport's at_beginning_of_minute has a type only where nothing answers at_beginning_of_minute ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of at_beginning_of_minute), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare at_beginning_of_minute on the app's class in the app's own signature files if you know its type there
        Time method at_beginning_of_month: activesupport's at_beginning_of_month has a type only where nothing answers at_beginning_of_month ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of at_beginning_of_month), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare at_beginning_of_month on the app's class in the app's own signature files if you know its type there
        Time method at_beginning_of_quarter: activesupport's at_beginning_of_quarter has a type only where nothing answers at_beginning_of_quarter ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of at_beginning_of_quarter), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare at_beginning_of_quarter on the app's class in the app's own signature files if you know its type there
        Time method at_beginning_of_week: activesupport's at_beginning_of_week has a type only where nothing answers at_beginning_of_week ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of at_beginning_of_week), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare at_beginning_of_week on the app's class in the app's own signature files if you know its type there
        Time method at_beginning_of_year: activesupport's at_beginning_of_year has a type only where nothing answers at_beginning_of_year ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of at_beginning_of_year), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare at_beginning_of_year on the app's class in the app's own signature files if you know its type there
        Time method at_end_of_day: activesupport's at_end_of_day has a type only where nothing answers at_end_of_day ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of at_end_of_day), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare at_end_of_day on the app's class in the app's own signature files if you know its type there
        Time method at_end_of_hour: activesupport's at_end_of_hour has a type only where nothing answers at_end_of_hour ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of at_end_of_hour), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare at_end_of_hour on the app's class in the app's own signature files if you know its type there
        Time method at_end_of_minute: activesupport's at_end_of_minute has a type only where nothing answers at_end_of_minute ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of at_end_of_minute), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare at_end_of_minute on the app's class in the app's own signature files if you know its type there
        Time method at_end_of_month: activesupport's at_end_of_month has a type only where nothing answers at_end_of_month ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of at_end_of_month), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare at_end_of_month on the app's class in the app's own signature files if you know its type there
        Time method at_end_of_quarter: activesupport's at_end_of_quarter has a type only where nothing answers at_end_of_quarter ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of at_end_of_quarter), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare at_end_of_quarter on the app's class in the app's own signature files if you know its type there
        Time method at_end_of_week: activesupport's at_end_of_week has a type only where nothing answers at_end_of_week ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of at_end_of_week), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare at_end_of_week on the app's class in the app's own signature files if you know its type there
        Time method at_end_of_year: activesupport's at_end_of_year has a type only where nothing answers at_end_of_year ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of at_end_of_year), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare at_end_of_year on the app's class in the app's own signature files if you know its type there
        Time method at_midday: activesupport's at_midday has a type only where nothing answers at_midday ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of at_midday), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare at_midday on the app's class in the app's own signature files if you know its type there
        Time method at_middle_of_day: activesupport's at_middle_of_day has a type only where nothing answers at_middle_of_day ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of at_middle_of_day), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare at_middle_of_day on the app's class in the app's own signature files if you know its type there
        Time method at_midnight: activesupport's at_midnight has a type only where nothing answers at_midnight ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of at_midnight), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare at_midnight on the app's class in the app's own signature files if you know its type there
        Time method at_noon: activesupport's at_noon has a type only where nothing answers at_noon ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of at_noon), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare at_noon on the app's class in the app's own signature files if you know its type there
        Time method beginning_of_day: activesupport's beginning_of_day has a type only where nothing answers beginning_of_day ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of beginning_of_day), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare beginning_of_day on the app's class in the app's own signature files if you know its type there
        Time method beginning_of_hour: activesupport's beginning_of_hour has a type only where nothing answers beginning_of_hour ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of beginning_of_hour), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare beginning_of_hour on the app's class in the app's own signature files if you know its type there
        Time method beginning_of_minute: activesupport's beginning_of_minute has a type only where nothing answers beginning_of_minute ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of beginning_of_minute), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare beginning_of_minute on the app's class in the app's own signature files if you know its type there
        Time method beginning_of_month: activesupport's beginning_of_month has a type only where nothing answers beginning_of_month ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of beginning_of_month), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare beginning_of_month on the app's class in the app's own signature files if you know its type there
        Time method beginning_of_quarter: activesupport's beginning_of_quarter has a type only where nothing answers beginning_of_quarter ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of beginning_of_quarter), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare beginning_of_quarter on the app's class in the app's own signature files if you know its type there
        Time method beginning_of_week: activesupport's beginning_of_week has a type only where nothing answers beginning_of_week ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of beginning_of_week), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare beginning_of_week on the app's class in the app's own signature files if you know its type there
        Time method beginning_of_year: activesupport's beginning_of_year has a type only where nothing answers beginning_of_year ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of beginning_of_year), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare beginning_of_year on the app's class in the app's own signature files if you know its type there
        Time method change: activesupport's change has a type only where nothing answers change ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of change), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare change on the app's class in the app's own signature files if you know its type there
        Time method days_ago: activesupport's days_ago has a type only where nothing answers days_ago ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of days_ago), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare days_ago on the app's class in the app's own signature files if you know its type there
        Time method days_since: activesupport's days_since has a type only where nothing answers days_since ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of days_since), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare days_since on the app's class in the app's own signature files if you know its type there
        Time method end_of_day: activesupport's end_of_day has a type only where nothing answers end_of_day ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of end_of_day), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare end_of_day on the app's class in the app's own signature files if you know its type there
        Time method end_of_hour: activesupport's end_of_hour has a type only where nothing answers end_of_hour ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of end_of_hour), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare end_of_hour on the app's class in the app's own signature files if you know its type there
        Time method end_of_minute: activesupport's end_of_minute has a type only where nothing answers end_of_minute ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of end_of_minute), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare end_of_minute on the app's class in the app's own signature files if you know its type there
        Time method end_of_month: activesupport's end_of_month has a type only where nothing answers end_of_month ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of end_of_month), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare end_of_month on the app's class in the app's own signature files if you know its type there
        Time method end_of_quarter: activesupport's end_of_quarter has a type only where nothing answers end_of_quarter ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of end_of_quarter), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare end_of_quarter on the app's class in the app's own signature files if you know its type there
        Time method end_of_week: activesupport's end_of_week has a type only where nothing answers end_of_week ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of end_of_week), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare end_of_week on the app's class in the app's own signature files if you know its type there
        Time method end_of_year: activesupport's end_of_year has a type only where nothing answers end_of_year ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of end_of_year), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare end_of_year on the app's class in the app's own signature files if you know its type there
        Time method in: activesupport's in has a type only where nothing answers in ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of in), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare in on the app's class in the app's own signature files if you know its type there
        Time method last_month: activesupport's last_month has a type only where nothing answers last_month ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of last_month), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare last_month on the app's class in the app's own signature files if you know its type there
        Time method last_quarter: activesupport's last_quarter has a type only where nothing answers last_quarter ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of last_quarter), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare last_quarter on the app's class in the app's own signature files if you know its type there
        Time method last_week: activesupport's last_week has a type only where nothing answers last_week ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of last_week), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare last_week on the app's class in the app's own signature files if you know its type there
        Time method last_weekday: activesupport's last_weekday has a type only where nothing answers last_weekday ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of last_weekday), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare last_weekday on the app's class in the app's own signature files if you know its type there
        Time method last_year: activesupport's last_year has a type only where nothing answers last_year ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of last_year), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare last_year on the app's class in the app's own signature files if you know its type there
        Time method midday: activesupport's midday has a type only where nothing answers midday ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of midday), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare midday on the app's class in the app's own signature files if you know its type there
        Time method middle_of_day: activesupport's middle_of_day has a type only where nothing answers middle_of_day ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of middle_of_day), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare middle_of_day on the app's class in the app's own signature files if you know its type there
        Time method midnight: activesupport's midnight has a type only where nothing answers midnight ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of midnight), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare midnight on the app's class in the app's own signature files if you know its type there
        Time method monday: activesupport's monday has a type only where nothing answers monday ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of monday), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare monday on the app's class in the app's own signature files if you know its type there
        Time method months_ago: activesupport's months_ago has a type only where nothing answers months_ago ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of months_ago), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare months_ago on the app's class in the app's own signature files if you know its type there
        Time method months_since: activesupport's months_since has a type only where nothing answers months_since ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of months_since), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare months_since on the app's class in the app's own signature files if you know its type there
        Time method next_day: activesupport's next_day has a type only where nothing answers next_day ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of next_day), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare next_day on the app's class in the app's own signature files if you know its type there
        Time method next_month: activesupport's next_month has a type only where nothing answers next_month ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of next_month), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare next_month on the app's class in the app's own signature files if you know its type there
        Time method next_occurring: activesupport's next_occurring has a type only where nothing answers next_occurring ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of next_occurring), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare next_occurring on the app's class in the app's own signature files if you know its type there
        Time method next_quarter: activesupport's next_quarter has a type only where nothing answers next_quarter ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of next_quarter), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare next_quarter on the app's class in the app's own signature files if you know its type there
        Time method next_week: activesupport's next_week has a type only where nothing answers next_week ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of next_week), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare next_week on the app's class in the app's own signature files if you know its type there
        Time method next_weekday: activesupport's next_weekday has a type only where nothing answers next_weekday ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of next_weekday), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare next_weekday on the app's class in the app's own signature files if you know its type there
        Time method next_year: activesupport's next_year has a type only where nothing answers next_year ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of next_year), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare next_year on the app's class in the app's own signature files if you know its type there
        Time method noon: activesupport's noon has a type only where nothing answers noon ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of noon), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare noon on the app's class in the app's own signature files if you know its type there
        Time method on_weekday?: activesupport's on_weekday? has a type only where nothing answers on_weekday? ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of on_weekday?), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare on_weekday? on the app's class in the app's own signature files if you know its type there
        Time method on_weekend?: activesupport's on_weekend? has a type only where nothing answers on_weekend? ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of on_weekend?), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare on_weekend? on the app's class in the app's own signature files if you know its type there
        Time method prev_day: activesupport's prev_day has a type only where nothing answers prev_day ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of prev_day), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare prev_day on the app's class in the app's own signature files if you know its type there
        Time method prev_month: activesupport's prev_month has a type only where nothing answers prev_month ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of prev_month), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare prev_month on the app's class in the app's own signature files if you know its type there
        Time method prev_occurring: activesupport's prev_occurring has a type only where nothing answers prev_occurring ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of prev_occurring), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare prev_occurring on the app's class in the app's own signature files if you know its type there
        Time method prev_quarter: activesupport's prev_quarter has a type only where nothing answers prev_quarter ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of prev_quarter), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare prev_quarter on the app's class in the app's own signature files if you know its type there
        Time method prev_week: activesupport's prev_week has a type only where nothing answers prev_week ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of prev_week), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare prev_week on the app's class in the app's own signature files if you know its type there
        Time method prev_weekday: activesupport's prev_weekday has a type only where nothing answers prev_weekday ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of prev_weekday), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare prev_weekday on the app's class in the app's own signature files if you know its type there
        Time method prev_year: activesupport's prev_year has a type only where nothing answers prev_year ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of prev_year), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare prev_year on the app's class in the app's own signature files if you know its type there
        Time method quarter: activesupport's quarter has a type only where nothing answers quarter ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of quarter), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare quarter on the app's class in the app's own signature files if you know its type there
        Time method seconds_since_midnight: activesupport's seconds_since_midnight has a type only where nothing answers seconds_since_midnight ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of seconds_since_midnight), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare seconds_since_midnight on the app's class in the app's own signature files if you know its type there
        Time method seconds_until_end_of_day: activesupport's seconds_until_end_of_day has a type only where nothing answers seconds_until_end_of_day ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of seconds_until_end_of_day), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare seconds_until_end_of_day on the app's class in the app's own signature files if you know its type there
        Time method since: activesupport's since has a type only where nothing answers since ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of since), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare since on the app's class in the app's own signature files if you know its type there
        Time method sunday: activesupport's sunday has a type only where nothing answers sunday ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of sunday), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare sunday on the app's class in the app's own signature files if you know its type there
        Time method tomorrow: activesupport's tomorrow has a type only where nothing answers tomorrow ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of tomorrow), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare tomorrow on the app's class in the app's own signature files if you know its type there
        Time method weeks_ago: activesupport's weeks_ago has a type only where nothing answers weeks_ago ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of weeks_ago), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare weeks_ago on the app's class in the app's own signature files if you know its type there
        Time method weeks_since: activesupport's weeks_since has a type only where nothing answers weeks_since ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of weeks_since), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare weeks_since on the app's class in the app's own signature files if you know its type there
        Time method years_ago: activesupport's years_ago has a type only where nothing answers years_ago ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of years_ago), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare years_ago on the app's class in the app's own signature files if you know its type there
        Time method years_since: activesupport's years_since has a type only where nothing answers years_since ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of years_since), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare years_since on the app's class in the app's own signature files if you know its type there
        Time method yesterday: activesupport's yesterday has a type only where nothing answers yesterday ahead of the method it read after the app booted, and app/services/overrides/error_summary_override.rb:20 may (a module mixed in where the boot does not run it, or a definition of yesterday), so it stays untyped
          fix: mix modules in where a class body or a boot block runs, or declare yesterday on the app's class in the app's own signature files if you know its type there
        Time method self.current: its type reads through `ActiveSupport::TimeZone#now`, which stays untyped here, so it does not hold either
          fix: give `ActiveSupport::TimeZone#now` its type, and this one follows
        Time added methods: libraries add methods to Ruby's class, and no signature declares 1 of them, so sigfactory writes them untyped, as the booted app reports them
          fix: declare a method in one of the app's signature files to give it a type
        Tracking methods from its library: the app opens Tracking, and its library defines 1 of its methods, which sigfactory writes untyped, as the booted app reports them
          fix: declare them in a signature file under sig/
        Tracking::Carrier methods: the signatures the app reads do not declare Tracking::Carrier, so sigfactory writes its methods untyped, as the booted app reports them
          fix: declare it in a signature file under sig/
        Tracking::LinkHelper methods: the signatures the app reads do not declare Tracking::LinkHelper, so sigfactory writes its methods untyped, as the booted app reports them
          fix: declare it in a signature file under sig/
        Tracking::Lookup methods: the signatures the app reads do not declare Tracking::Lookup, so sigfactory writes its methods untyped, as the booted app reports them
          fix: declare it in a signature file under sig/
        Tracking::Page methods: the signatures the app reads do not declare Tracking::Page, so sigfactory writes its methods untyped, as the booted app reports them
          fix: declare it in a signature file under sig/
        Tracking::Record methods: the signatures the app reads do not declare Tracking::Record, so sigfactory writes its methods untyped, as the booted app reports them
          fix: declare it in a signature file under sig/
        Tracking::Scan methods: the signatures the app reads do not declare Tracking::Scan, so sigfactory writes the methods its library defines untyped, around its columns and associations, as the booted app reports them
          fix: declare it in a signature file under sig/
        Tracking::Scan::ActiveRecord_AssociationRelation methods in_batches: a shipped contract types them on Tracking::Scan::ActiveRecord_Relation, and no contract has read the association relation's answers, which load its records with a def of its own (exec_queries), so they stay untyped
        Tracking::Shipment methods: the signatures the app reads do not declare Tracking::Shipment, so sigfactory writes the methods its library defines untyped, around its columns and associations, as the booted app reports them
          fix: declare it in a signature file under sig/
        Tracking::Shipment::ActiveRecord_AssociationRelation methods in_batches: a shipped contract types them on Tracking::Shipment::ActiveRecord_Relation, and no contract has read the association relation's answers, which load its records with a def of its own (exec_queries), so they stay untyped
        Tracking::Weight methods: the signatures the app reads do not declare Tracking::Weight, so sigfactory writes its methods untyped, as the booted app reports them
          fix: declare it in a signature file under sig/
        actionpack: 2 classes and modules that no signature the app reads declares, written untyped as the booted app reports them
        factory_bot: 10 classes and modules that no signature the app reads declares, written untyped as the booted app reports them
        sqlite3: 2 classes and modules that no signature the app reads declares, written untyped as the booted app reports them
          sigfactory has no type of its own for them yet; sigfactory untyped --all lists each
      TEXT
    end
  end

  def test_untyped_json_prints_one_object_per_entry
    Shop.ruby!(self)
    in_copy do |dir|
      _, out, = Shop.sigfactory(dir, "untyped", "--json")
      entries = out.lines.map { JSON.parse(_1) }
      assert_includes entries, { "owner" => "Comment", "subject" => "association commentable",
                                 "reason" => "a polymorphic association can hold a record of any model", "fix" => nil, "library" => nil }
      assert_includes entries, { "owner" => "ActiveRecord::Base", "subject" => "methods",
                                 "reason" => "the signatures the app reads do not declare ActiveRecord::Base, so sigfactory writes its methods untyped, as the booted app reports them (it comes from activerecord)",
                                 "fix" => nil, "library" => "activerecord" }
      assert_equal 690, entries.size
    end
  end

  def test_check_needs_a_steepfile
    in_copy do |dir|
      FileUtils.rm(File.join(dir, "Steepfile"))
      status, out, err = Shop.sigfactory(dir, "check")
      assert_equal [2, ""], [status, out]
      assert_equal "sigfactory: there is no Steepfile in #{File.realpath(dir)}\n", err.sub(dir, File.realpath(dir))
    end
  end

  def test_an_unknown_command_or_option_prints_the_usage
    in_copy do |dir|
      status, out, err = Shop.sigfactory(dir, "facts", "--frozen")
      assert_equal [2, ""], [status, out]
      assert_equal "sigfactory: invalid option: --frozen\n#{Sigfactory::CLI::USAGE}", err
      assert_equal [2, "", Sigfactory::CLI::USAGE], Shop.sigfactory(dir, "lint")
      assert_equal [2, "", Sigfactory::CLI::USAGE], Shop.exe(dir)
    end
  end

  def test_the_checker_is_the_one_the_environment_names
    named = { "scarp" => Sigfactory::ScarpProject, "steep" => Sigfactory::Project }[ENV[Sigfactory::ScarpProject::CHECKER]] or skip("no checker is named")
    assert_instance_of named, Sigfactory::Project.open(Shop::DIR)
  end

  # rbs 4.3.0 ships signatures of weakref and more, and init writes the
  # names the rbs of its day ships, once. An app that then takes an older
  # rbs keeps those lines.
  def test_a_library_of_ruby_that_this_rbs_does_not_ship_is_left_out_with_a_note
    names = %w[english fcntl io-nonblock weakref].reject { RBS::EnvironmentLoader.new.has_library?(library: _1, version: nil) }
    skip "this rbs ships them all" if names.empty?
    in_copy do |dir|
      path = File.join(dir, "Steepfile")
      File.write(path, "#{File.read(path)}\nlibrary #{names.map(&:inspect).join(", ")}, \"json\"\n")
      written = File.read(path)
      status, out, err = Shop.sigfactory(dir, "check", "app/models/coupon.rb")
      assert_equal [0, ""], [status, out], err
      assert_equal "sigfactory: rbs #{RBS::VERSION} ships no signatures for #{names.map(&:inspect).join(", ")}, which Steepfile names as a library; " \
                   "sigfactory reads the project without #{names.size == 1 ? "it" : "them"}\n0 diagnostics\n", err
      assert_equal written, File.read(path)
    end
  end

  # A misspelled name is no library of Ruby, so nothing is left out.
  def test_every_library_no_signatures_are_found_for_is_named_at_once
    in_copy do |dir|
      File.write(File.join(dir, "Steepfile"), "\nlibrary \"jsonn\", \"tmpdirr\", \"json\"\n", mode: "a")
      status, out, err = Shop.sigfactory(dir, "check")
      assert_equal [2, ""], [status, out]
      assert_equal "sigfactory: rbs #{RBS::VERSION} finds no signatures for \"jsonn\", \"tmpdirr\", which Steepfile names as a library; " \
                   "run sigfactory in the app's bundle, or remove only those names from the library line\n", err
    end
  end

  def test_facts_refresh_when_old_facts_name_a_library_this_rbs_lacks
    # The refresh boots the app. A copy with no database boots to no
    # models, which is the refusal below, not this refresh.
    Dir.mktmpdir do |tmp|
      dir = Shop.copy(tmp, database: true)
      facts_path = File.join(dir, Sigfactory::Workspace::FACTS)
      data = JSON.parse(File.read(facts_path, encoding: "UTF-8"))
      %w[asked loaded read].each { data["libraries"][_1] << "not_a_real_stdlib" }
      File.write(facts_path, JSON.pretty_generate(data))

      status, _, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, err
      refreshed = JSON.parse(File.read(facts_path, encoding: "UTF-8"))
      %w[asked loaded read].each do |key|
        refute_includes refreshed["libraries"][key], "not_a_real_stdlib"
      end
      assert_equal 8, refreshed["models"].size
    end
  end

  def test_a_boot_that_finds_no_models_does_not_replace_the_facts
    # The stale library name is what makes rbs boot again. With no
    # database and no schema file, that boot finds no models. The facts and
    # the model signature must stay, and check must not exit 0.
    Dir.mktmpdir do |tmp|
      dir = Shop.copy(tmp, database: true)
      facts_path = File.join(dir, Sigfactory::Workspace::FACTS)
      signature = File.join(dir, "sig/sigfactory/comment.rbs")
      data = JSON.parse(File.read(facts_path, encoding: "UTF-8"))
      %w[asked loaded read].each { data["libraries"][_1] << "not_a_real_stdlib" }
      File.write(facts_path, JSON.pretty_generate(data))
      before_facts = File.read(facts_path)
      before_signature = File.read(signature)
      FileUtils.rm(File.join(dir, "db/development.sqlite3"))
      FileUtils.rm(File.join(dir, "db/schema.rb"))

      status, _, err = Shop.sigfactory(dir, "rbs")
      assert_equal 1, status
      assert_includes err, "the boot found no models"
      assert_equal before_facts, File.read(facts_path)
      assert_equal before_signature, File.read(signature)
      assert_equal 8, JSON.parse(File.read(facts_path))["models"].size

      File.write(File.join(dir, "app/probe_bad.rb"), "Comment.where(bdy: \"x\")\n")
      check_status, check_out, check_err = Shop.sigfactory(dir, "check", "--no-baseline", "app/probe_bad.rb")
      refute_equal 0, check_status
      assert_includes check_err, "the boot found no models"
      refute_includes check_out, "0 diagnostics"
    end
  end

  def test_an_unreadable_facts_file_is_not_replaced_by_an_empty_boot
    # facts() treats an unreadable file as missing. Without this refusal
    # the empty boot writes 0 models, check rewrites the model signature,
    # and a bad column query exits 0.
    Dir.mktmpdir do |tmp|
      dir = Shop.copy(tmp, database: true)
      facts_path = File.join(dir, Sigfactory::Workspace::FACTS)
      signature = File.join(dir, "sig/sigfactory/comment.rbs")
      File.write(facts_path, "{not json")
      before_signature = File.read(signature)
      FileUtils.rm(File.join(dir, "db/development.sqlite3"))
      FileUtils.rm(File.join(dir, "db/schema.rb"))

      status, _, err = Shop.sigfactory(dir, "facts")
      assert_equal 1, status
      assert_includes err, "could not be read"
      assert_equal "{not json", File.read(facts_path)
      assert_equal before_signature, File.read(signature)

      File.write(File.join(dir, "app/probe_bad.rb"), "Comment.where(bdy: \"x\")\n")
      check_status, check_out, check_err = Shop.sigfactory(dir, "check", "--no-baseline", "app/probe_bad.rb")
      refute_equal 0, check_status
      assert_includes check_err, "could not be read"
      refute_includes check_out, "0 diagnostics"
      assert_equal before_signature, File.read(signature)
    end
  end

  def test_a_missing_facts_file_does_not_replace_signatures_with_an_empty_boot
    # Deleting the facts leaves the model signatures. A boot that finds
    # no models must not treat that as a first run: check would rewrite
    # the signatures and then report nothing.
    Dir.mktmpdir do |tmp|
      dir = Shop.copy(tmp, database: true)
      facts_path = File.join(dir, Sigfactory::Workspace::FACTS)
      signature = File.join(dir, "sig/sigfactory/comment.rbs")
      File.delete(facts_path)
      before_signature = File.read(signature)
      FileUtils.rm(File.join(dir, "db/development.sqlite3"))
      FileUtils.rm(File.join(dir, "db/schema.rb"))

      status, _, err = Shop.sigfactory(dir, "facts")
      assert_equal 1, status
      assert_includes err, "already holds signatures"
      refute File.exist?(facts_path)
      assert_equal before_signature, File.read(signature)

      File.write(File.join(dir, "app/probe_bad.rb"), "Comment.where(bdy: \"x\")\n")
      check_status, check_out, check_err = Shop.sigfactory(dir, "check", "--no-baseline", "app/probe_bad.rb")
      refute_equal 0, check_status
      assert_includes check_err, "already holds signatures"
      refute_includes check_out, "0 diagnostics"
      assert_equal before_signature, File.read(signature)
    end
  end

  # The Steepfile holds the name, so facts made again would change nothing.
  def test_an_unknown_library_message_names_the_rbs_version_and_the_steepfile
    in_copy do |dir|
      steepfile = File.join(dir, "Steepfile")
      File.write(steepfile, File.read(steepfile).sub('signature "sig"', "signature \"sig\"\n  library \"not_a_real_stdlib\""))

      status, out, err = Shop.sigfactory(dir, "check")
      assert_equal [2, ""], [status, out]
      assert_equal "sigfactory: rbs #{RBS::VERSION} finds no signatures for \"not_a_real_stdlib\", which Steepfile names as a library; " \
                   "run sigfactory in the app's bundle, or remove only that name from the library line\n", err
    end
  end
end
