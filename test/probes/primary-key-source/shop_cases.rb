# Ticket uses a string key beside a physical integer id. After reload
# and a key change, Rails reads the new number and remembers the old one.
SHOP = {
  "write" => {
    "app/models/cast_ticket.rb" => <<~RUBY,
      class CastTicket < ApplicationRecord
        self.table_name = "tracking_shipments"
        self.primary_key = "number"
        def invalid_key = id.to_intt
        def current_key = id
        def old_key = id_was
        def database_key = id_in_database
      end
    RUBY
    "app/models/cast_child.rb" => <<~RUBY,
      class CastChild < CastTicket
        attribute :number, :integer
      end
    RUBY
    "app/models/label_ticket.rb" => <<~RUBY,
      class LabelTicket < ApplicationRecord
        self.table_name = "tracking_shipments"
        self.primary_key = "number"
        def inherited_key = id
      end
    RUBY
    "app/models/numeric_ticket.rb" => <<~RUBY,
      class NumericTicket < LabelTicket
        self.primary_key = "id"
      end
    RUBY
    "app/models/nullable_ticket.rb" => <<~RUBY,
      class NullableTicket < ApplicationRecord
        self.table_name = "orders"
        self.primary_key = "coupon_id"
        def optional = id
        def bad_optional = id.upcase
      end
    RUBY
    "app/models/text_date_scan.rb" => <<~RUBY,
      class TextDateScan < ApplicationRecord
        self.table_name = "tracking_scans"
        self.primary_key = "place"
        attribute :place, :date
        def compact = TextDateScan.new(id: 20241231, shipment_id: 1).tap(&:save!).reload.id
        def current_key = id
        def stored_key = id_in_database
      end
    RUBY
    "app/models/text_datetime_scan.rb" => <<~RUBY,
      class TextDatetimeScan < ApplicationRecord
        self.table_name = "tracking_scans"
        self.primary_key = "place"
        attribute :place, :datetime
        def compact
          scan = TextDatetimeScan.new(shipment_id: 1)
          scan.assign_attributes(id: 20250322)
          scan.save!
          scan.reload.id
        end
      end
    RUBY
    "app/models/native_scan.rb" => <<~RUBY,
      class NativeScan < ApplicationRecord
        self.table_name = "tracking_scans"
        self.primary_key = "scanned_at"
        def compact
          scan = NativeScan.new(id: 20241231, shipment_id: 1, place: "East")
          scan.save!
          scan.reload.id
        end
      end
    RUBY
    "app/models/calendar_scan.rb" => <<~RUBY,
      class CalendarScan < ApplicationRecord
        self.table_name = "tracking_scans"
        self.primary_key = "shipment_id"
        attribute :shipment_id, :date
        def current_key = id
        def before_change = id_was
        def stored_key = id_in_database
        def added = CalendarScan.new(id: 3, place: "East").tap(&:save!).reload.id
      end
    RUBY
    "app/models/clock_scan.rb" => <<~RUBY,
      class ClockScan < ApplicationRecord
        self.table_name = "tracking_scans"
        self.primary_key = "shipment_id"
        attribute :shipment_id, :time
        def current_key = id
      end
    RUBY
    "app/models/moment_scan.rb" => <<~RUBY,
      class MomentScan < ApplicationRecord
        self.table_name = "tracking_scans"
        self.primary_key = "shipment_id"
        attribute :shipment_id, :datetime
        def current_key = id
        def before_change = id_was
      end
    RUBY
    "app/models/binary_scan.rb" => <<~RUBY,
      class BinaryScan < ApplicationRecord
        self.table_name = "tracking_shipments"
        self.primary_key = "number"
        attribute :number, :binary
        def fresh_key = BinaryScan.new(id: 3).id
        def current_key = id
        def stored_key = id_in_database
        def invalid = id.to_intt
        def written = (self.id = 3).succ
        def assigned
          assign_attributes(id: 3)
          id
        end
      end
    RUBY
    "app/models/flag_scan.rb" => <<~RUBY,
      class FlagScan < ApplicationRecord
        self.table_name = "tracking_scans"
        self.primary_key = "shipment_id"
        attribute :shipment_id, :boolean
        def added = FlagScan.new(id: 1, place: "East").tap(&:save!).reload.id
        def changed_key
          self.id = 0
          save!
          reload.id
        end
        def assigned_key
          assign_attributes(id: 1)
          save!
          reload.id
        end
        def written = (self.id = 1).succ
        def computed = (self.id = "1".to_i).succ
        def nonzero = FlagScan.new(id: 2, place: "East").tap(&:save!).reload.id
        def bad = (self.id = 1).upcase
      end
    RUBY
    "app/models/stage_record.rb" => <<~RUBY,
      class StageRecord < ApplicationRecord
        self.table_name = "orders"
        self.primary_key = "total"
        enum :total, { ready: 0, sent: 1 }, default: :ready
        def label = id
        def original = id_was
        def stored = id_in_database
      end
    RUBY
    "app/models/default_scan.rb" => <<~RUBY,
      class DefaultScan < ApplicationRecord
        self.table_name = "tracking_scans"
        self.primary_key = "shipment_id"
        enum :shipment_id, { local: 1, distant: 2 }, default: 3
        def key = id
      end
    RUBY
    "app/models/overridden_scan.rb" => <<~RUBY,
      class OverriddenScan < ApplicationRecord
        self.table_name = "tracking_scans"
        self.primary_key = "shipment_id"
        enum :shipment_id, { local: 1, distant: 2 }, default: :local
        attribute :shipment_id, default: :other
        def key = id
      end
    RUBY
    "app/models/lazy_scan.rb" => <<~RUBY,
      class LazyScan < ApplicationRecord
        self.table_name = "tracking_scans"
        self.primary_key = "shipment_id"
        enum :shipment_id, { local: 1, distant: 2 }, default: -> { 2 + 1 }
        def key = id
        def ordinary = place
      end
    RUBY
    "app/models/aliased_scan.rb" => <<~RUBY,
      class AliasedScan < ApplicationRecord
        self.table_name = "tracking_scans"
        self.primary_key = "place"
        enum :shipment_id, { local: 1, distant: 2 }, validate: true
        alias_attribute :id, :shipment_id
        def current_key = id
        def ordinary = place
      end
    RUBY
    "app/models/deferred_scan.rb" => <<~RUBY,
      class DeferredScan < ApplicationRecord
        self.table_name = "tracking_scans"
        self.primary_key = "shipment_id"
        enum :shipment_id, { local: 1, distant: 2 }, validate: true
        def current_key = id
        def assigned
          assign_attributes(id: 3)
          id
        end
        def ordinary = place
      end
    RUBY
    "app/models/zone_scan.rb" => <<~RUBY,
      class ZoneScan < ApplicationRecord
        self.table_name = "tracking_scans"
        self.primary_key = "shipment_id"
        enum :shipment_id, { local: 1, distant: 2, remote: 3 }
        def added = ZoneScan.new(id: 1, place: "East").tap(&:save!).reload.id
        def changed_key
          self.id = 2
          save!
          reload.id
        end
        def assigned_key
          assign_attributes(id: 3)
          save!
          reload.id
        end
        def unknown_key = self.id = 4
      end
    RUBY
    "app/models/scan_parent.rb" => <<~RUBY,
      class ScanParent < ApplicationRecord
        self.table_name = "tracking_scans"
        self.primary_key = "shipment_id"
        def bad_new = ScanParent.new(id: "", place: "east").save!
        def bad_set
          self.id = ""
          save!
        end
        def bad_assign = assign_attributes(id: "")
        def visible = id
      end
    RUBY
    "app/models/scan_place.rb" => <<~RUBY,
      class ScanPlace < ScanParent
        self.primary_key = "place"
      end
    RUBY
    "app/models/scan_child.rb" => <<~RUBY,
      class ScanChild < ScanTicket
        self.primary_key = "id"
      end
    RUBY
    "app/models/scan_ticket.rb" => <<~RUBY,
      class ScanTicket < ApplicationRecord
        self.table_name = "tracking_scans"
        self.primary_key = "shipment_id"

        def matching = id
        def bad = id.upcase
        def bad_new = ScanTicket.new(id: []).save!
        def bad_set
          self.id = []
          save!
        end
      end
    RUBY
    "app/models/ticket.rb" => <<~RUBY
      class Ticket < ApplicationRecord
        self.table_name = "tracking_shipments"
        self.primary_key = "number"
        alias_attribute :physical, :id
        def created_with_integer = Ticket.new(id: 26).tap(&:save!).reload.id
        def changed_with_integer
          self.id = 27
          save!
          reload.id
        end
        def assigned_with_integer
          assign_attributes(id: 28)
          save!
          reload.id
        end
        def actual_column = physical
        def bad_conversion = physical.upcase
        def bad_write = self.physical = []
        def invalid_key = id.fetch(:name)
        def invalid_previous = id_was.fetch(:name)
        def invalid_stored = id_in_database.fetch(:name)

        def fresh = Ticket.new.id.downcase
        def typo = id.to_intt
        def visible = id
        def previous = id_was
        def stored = id_in_database
        def printed = number
        def ordinary = Coupon.first!.id
      end
    RUBY
  }
}.freeze
CASES = [
  ["child casts key", nil, "1", "CastTicket#current_key"],
  ["child casts old key", nil, "1", "CastTicket#old_key"],
  ["child casts stored key", nil, "1", "CastTicket#database_key"],
  ["parent keeps string key", nil, '"1"', "CastTicket#current_key"],
  ["child resets key", nil, "1", "LabelTicket#inherited_key"],
  ["parent string key", nil, '"xyz"', "LabelTicket#inherited_key"],
  ["nullable key", nil, "nil", "NullableTicket#optional"],
  ["compact integer on a native column", nil, "20241231", "NativeScan#compact"],
  ["fresh date on text", nil, "3", "TextDateScan#current_key"],
  ["compact date on text", nil, "require 'date'; Date.new(2024, 12, 31)", "TextDateScan#compact"],
  ["compact datetime on text", nil, "Instance[%w[ActiveSupport::TimeWithZone Object]]", "TextDatetimeScan#compact"],
  ["reloaded date on text", nil, "nil", "TextDateScan#current_key"],
  ["stored date on text", nil, "nil", "TextDateScan#stored_key"],
  ["date key", nil, "3", "CalendarScan#current_key"],
  ["date key before change", nil, "3", "CalendarScan#before_change"],
  ["date key in database", nil, "3", "CalendarScan#stored_key"],
  ["added date key", nil, "3", "CalendarScan#added"],
  ["datetime key", nil, "3", "MomentScan#current_key"],
  ["datetime key before change", nil, "3", "MomentScan#before_change"],
  ["time key before save", nil, "3", "ClockScan#current_key"],
  ["fresh binary key", nil, "3", "BinaryScan#fresh_key"],
  ["assigned binary key", nil, "3", "BinaryScan#assigned"],
  ["current binary key", nil, "3", "BinaryScan#current_key"],
  ["saved binary key", nil, '"3"', "BinaryScan#current_key"],
  ["stored binary key", nil, '"3"', "BinaryScan#stored_key"],
  ["binary input", nil, "4", "BinaryScan#written"],
  ["create boolean key", nil, "true", "FlagScan#added"],
  ["set boolean key", nil, "false", "FlagScan#changed_key"],
  ["assign boolean key", nil, "true", "FlagScan#assigned_key"],
  ["boolean key input", nil, "2", "FlagScan#written"],
  ["computed boolean input", nil, "2", "FlagScan#computed"],
  ["nonzero boolean input", nil, "true", "FlagScan#nonzero"],
  ["fresh enum key", nil, '"ready"', "StageRecord#label"],
  ["original enum key", nil, "0", "StageRecord#original"],
  ["stored enum key", nil, "0", "StageRecord#stored"],
  ["unmapped integer default", nil, "3", "DefaultScan#key"],
  ["replacement default", nil, ":other", "OverriddenScan#key"],
  ["computed default", nil, "3", "LazyScan#key"],
  ["ordinary text beside computed default", nil, '"East"', "LazyScan#ordinary"],
  ["deferred mapped key", nil, '"local"', "DeferredScan#current_key"],
  ["deferred unknown key", nil, "3", "DeferredScan#current_key"],
  ["alias to deferred key", nil, "3", "AliasedScan#current_key"],
  ["alias to deferred label", nil, '"local"', "AliasedScan#current_key"],
  ["ordinary key beside deferred alias", nil, '"East"', "AliasedScan#ordinary"],
  ["deferred arbitrary input", nil, "[3]", "DeferredScan#current_key"],
  ["deferred assignment", nil, "3", "DeferredScan#assigned"],
  ["ordinary text beside deferred key", nil, '"East"', "DeferredScan#ordinary"],
  ["new mapped key", nil, '"local"', "ZoneScan#added"],
  ["set mapped key", nil, '"distant"', "ZoneScan#changed_key"],
  ["assign mapped key", nil, '"remote"', "ZoneScan#assigned_key"],
  ["parent integer key", nil, "7", "ScanParent#visible"],
  ["child text key", nil, '"east"', "ScanParent#visible"],
  ["matching integer key", nil, "7", "ScanTicket#matching"],
  ["key reader", nil, '"xyz"', "Ticket#visible"],
  ["key before change", nil, '"abc"', "Ticket#previous"],
  ["stored key", nil, '"abc"', "Ticket#stored"],
  ["number reader", nil, '"xyz"', "Ticket#printed"],
  ["create with integer", nil, '"26"', "Ticket#created_with_integer"],
  ["write integer", nil, '"27"', "Ticket#changed_with_integer"],
  ["assign integer", nil, '"28"', "Ticket#assigned_with_integer"],
  ["physical id alias", nil, "1", "Ticket#actual_column"],
  ["ordinary id", nil, "1", "Ticket#ordinary"]
].freeze
