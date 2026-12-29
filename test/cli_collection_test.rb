# frozen_string_literal: true

require "test_helper"

class CLICollectionTest < Minitest::Test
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
        Date method last_weekday: sigfactory has a type for it, and here Time#prev_day, which it calls, is answered by Time#prev_day in activesupport/lib/active_support/core_ext/time/calculations.rb, so it stays untyped
          fix: declare last_weekday on the app's class in the app's own signature files if you know its type there
        Date method next_weekday: sigfactory has a type for it, and here Time#next_day, which it calls, is answered by Time#next_day in activesupport/lib/active_support/core_ext/time/calculations.rb, so it stays untyped
          fix: declare next_weekday on the app's class in the app's own signature files if you know its type there
        Date method prev_weekday: sigfactory has a type for it, and here Time#prev_day, which it calls, is answered by Time#prev_day in activesupport/lib/active_support/core_ext/time/calculations.rb, so it stays untyped
          fix: declare prev_weekday on the app's class in the app's own signature files if you know its type there
        Date method all_day, Date method all_month, Date method all_quarter, and 120 more (123 in all; --all lists each): its type reads through `ActiveSupport::Duration#since`, which stays untyped here, so it does not hold either
          fix: give `ActiveSupport::Duration#since` its type, and this one follows
        Date method self.current: its type reads through `ActiveSupport::TimeZone#today`, which stays untyped here, so it does not hold either
          fix: give `ActiveSupport::TimeZone#today` its type, and this one follows
        Date method self.tomorrow: its type reads through `ActiveSupport::TimeZone#today`, which stays untyped here, so it does not hold either
          fix: give `ActiveSupport::TimeZone#today` its type, and this one follows
        Date method self.yesterday: its type reads through `ActiveSupport::TimeZone#today`, which stays untyped here, so it does not hold either
          fix: give `ActiveSupport::TimeZone#today` its type, and this one follows
        DateTime method self.current: its type reads through `ActiveSupport::TimeZone#now`, which stays untyped here, so it does not hold either
          fix: give `ActiveSupport::TimeZone#now` its type, and this one follows
        Fiber added methods: libraries add methods to Ruby's class, and no signature declares 2 of them, so sigfactory writes them untyped, as the booted app reports them
          fix: declare a method in one of the app's signature files to give it a type
        GiftCoupon attribute code: UpcaseString is a type sigfactory does not know
          fix: add to config/sigfactory.rb: Sigfactory.attribute_type "UpcaseString", reads: <class a read returns>, writes: [<classes an assignment accepts>]
        GiftCoupon::ActiveRecord_AssociationRelation methods in_batches: a shipped contract types them on GiftCoupon::ActiveRecord_Relation, and no contract has read the association relation's answers, which load its records with a def of its own (exec_queries), so they stay untyped
        Kernel added methods: libraries add methods to Ruby's module, and no signature declares 1 of them, so sigfactory writes them untyped, as the booted app reports them
          fix: declare a method in one of the app's signature files to give it a type
        LineItem method destroy: sigfactory has a type for it, and app/models/line_item.rb:10 may give destroy another body or value on one object or while the app runs, so it stays untyped
          fix: give that object another name to answer, or declare destroy on LineItem in the app's own signature files if you know its type there
        LineItem method destroy!: its type reads through `LineItem#destroy`, which stays untyped here, so it does not hold either
          fix: give `LineItem#destroy` its type, and this one follows
        LineItem method summary: app/services/overrides/error_summary_override.rb:6 may give it another body after the boot, so its arguments and result stay untyped
        LineItem::ActiveRecord_AssociationRelation methods in_batches: a shipped contract types them on LineItem::ActiveRecord_Relation, and no contract has read the association relation's answers, which load its records with a def of its own (exec_queries), so they stay untyped
        Object method in?: activesupport's in? has a type only where nothing answers in? ahead of the method it read after the app booted, and app/services/shipping_quote.rb:7 may (a module mixed in where the boot does not run it, or a definition of in?), so it stays untyped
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
        String added methods: libraries add methods to Ruby's class, and no signature declares 3 of them, so sigfactory writes them untyped, as the booted app reports them
          fix: declare a method in one of the app's signature files to give it a type
        Thread added methods: libraries add methods to Ruby's class, and no signature declares 2 of them, so sigfactory writes them untyped, as the booted app reports them
          fix: declare a method in one of the app's signature files to give it a type
        Time method last_weekday: sigfactory has a type for it, and here Time#prev_day, which it calls, is answered by Time#prev_day in activesupport/lib/active_support/core_ext/time/calculations.rb, so it stays untyped
          fix: declare last_weekday on the app's class in the app's own signature files if you know its type there
        Time method next_weekday: sigfactory has a type for it, and here Time#next_day, which it calls, is answered by Time#next_day in activesupport/lib/active_support/core_ext/time/calculations.rb, so it stays untyped
          fix: declare next_weekday on the app's class in the app's own signature files if you know its type there
        Time method prev_weekday: sigfactory has a type for it, and here Time#prev_day, which it calls, is answered by Time#prev_day in activesupport/lib/active_support/core_ext/time/calculations.rb, so it stays untyped
          fix: declare prev_weekday on the app's class in the app's own signature files if you know its type there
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
end
