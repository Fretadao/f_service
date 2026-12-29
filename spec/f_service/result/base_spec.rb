# frozen_string_literal: true

require 'spec_helper'
require 'json'
require 'objspace'

RSpec.describe FService::Result::Base do
  describe 'not implmented methods' do
    let(:test_class) { Class.new(described_class) }

    %i[and_then successful? failed? value value! error].each do |method_name|
      context 'when subclasses do not override methods' do
        subject(:method_call) { test_class.new.public_send(method_name) }

        it "raises error on '#{method_name}' call" do
          expect { method_call }.to raise_error NotImplementedError, "called #{method_name} on class Result::Base"
        end
      end
    end
  end

  describe '#initialize' do
    context 'when types are omitted' do
      subject(:base_result) { described_class.new }

      it { expect(base_result.types).to eq([]) }
      it { expect(base_result).not_to be_frozen }
    end

    context 'when types are provided' do
      it 'stores the provided types' do
        expect(described_class.new(%i[created persisted]).types).to eq(%i[created persisted])
      end

      it 'does not allocate an extra array for matching types' do
        types = [:created].freeze
        counts = {}
        FService::Result::Success.new('ok', types)
        ObjectSpace.count_objects(counts)

        arrays_allocated = begin
          GC.disable
          arrays_before = ObjectSpace.count_objects(counts)[:T_ARRAY]
          10.times { FService::Result::Success.new('ok', types) }
          ObjectSpace.count_objects(counts)[:T_ARRAY] - arrays_before
        ensure
          GC.enable
        end

        expect(arrays_allocated).to eq(0)
      end

      it 'preserves identical object shape between unmatched frozen and matched results' do
        unmatched_result = FService::Result::Success.new('ok', [:created]).freeze
        matched_result = FService::Result::Success.new('ok', [:created]).on_success(:created) { nil }

        expect(JSON.parse(ObjectSpace.dump(unmatched_result))['shape_id'])
          .to eq(JSON.parse(ObjectSpace.dump(matched_result))['shape_id'])
      end
    end
  end

  describe '#to_ary' do
    context 'when the result is a Failure' do
      context 'and no callback has matched' do
        context 'and the result is unfrozen' do
          let(:unfrozen_failure) { FService::Result::Failure.new('invalid', %i[unprocessable client_error]) }

          it { expect(unfrozen_failure.to_ary).to eq(['invalid', nil]) }
        end

        context 'and the result is frozen' do
          let(:frozen_failure) { FService::Result::Failure.new('invalid', %i[unprocessable client_error]).freeze }

          it { expect(frozen_failure.to_ary).to eq(['invalid', nil]) }
          it { expect(frozen_failure.or_else { |error, matched_type| [error, matched_type] }).to eq(['invalid', nil]) }
        end
      end

      context 'and a non-matching #on_failure callback ran' do
        let(:unmatched_failure) do
          FService::Result::Failure.new('invalid', [:unprocessable]).on_failure(:not_found) { nil }
        end

        it { expect(unmatched_failure.to_ary).to eq(['invalid', nil]) }
      end

      context 'and an #on_failure callback matched' do
        context 'and it matched through unhandled: true without matching target types' do
          let(:fallback_failure) do
            FService::Result::Failure.new('invalid', [:unprocessable]).on_failure(:not_found, unhandled: true) { nil }
          end

          it { expect(fallback_failure.to_ary).to eq(['invalid', nil]) }
        end

        context 'and no target types were given' do
          context 'but the result has no types' do
            let(:untyped_failure) { FService::Result::Failure.new('invalid').on_failure { nil } }

            it { expect(untyped_failure.to_ary).to eq(['invalid', nil]) }
          end

          context 'and the result has types' do
            let(:typed_failure) do
              FService::Result::Failure.new('invalid', %i[unprocessable client_error]).on_failure { nil }
            end

            it { expect(typed_failure.to_ary).to eq(['invalid', :unprocessable]) }
          end
        end

        context 'and target types were given' do
          let(:targeted_failure) do
            FService::Result::Failure
              .new('invalid', %i[unprocessable client_error])
              .on_failure(:client_error, :unprocessable) { nil }
          end

          it { expect(targeted_failure.to_ary).to eq(['invalid', :client_error]) }
        end
      end
    end

    context 'when the result is a Success' do
      context 'and no callback has matched' do
        context 'and the result is unfrozen' do
          let(:unfrozen_success) { FService::Result::Success.new('ok', %i[created persisted]) }

          it { expect(unfrozen_success.to_ary).to eq(['ok', nil]) }
        end

        context 'and the result is frozen' do
          let(:frozen_success) { FService::Result::Success.new('ok', %i[created persisted]).freeze }

          it { expect(frozen_success.to_ary).to eq(['ok', nil]) }
          it { expect(frozen_success.and_then { |val, matched_type| [val, matched_type] }).to eq(['ok', nil]) }
        end
      end

      context 'and a non-matching #on_success callback ran' do
        let(:unmatched_success) { FService::Result::Success.new('ok', [:created]).on_success(:persisted) { nil } }

        it { expect(unmatched_success.to_ary).to eq(['ok', nil]) }
      end

      context 'and an #on_success callback matched' do
        context 'and it matched through unhandled: true without matching target types' do
          let(:fallback_success) do
            FService::Result::Success.new('ok', [:created]).on_success(:persisted, unhandled: true) { nil }
          end

          it { expect(fallback_success.to_ary).to eq(['ok', nil]) }
        end

        context 'and no target types were given' do
          context 'but the result has no types' do
            let(:untyped_success) { FService::Result::Success.new('ok').on_success { nil } }

            it { expect(untyped_success.to_ary).to eq(['ok', nil]) }
          end

          context 'and the result has types' do
            let(:typed_success) { FService::Result::Success.new('ok', %i[created persisted]).on_success { nil } }

            it { expect(typed_success.to_ary).to eq(['ok', :created]) }
          end
        end

        context 'and target types were given' do
          let(:targeted_success) do
            FService::Result::Success.new('ok', %i[created persisted]).on_success(:persisted, :created) { nil }
          end

          it { expect(targeted_success.to_ary).to eq(['ok', :persisted]) }
        end
      end
    end
  end
end
