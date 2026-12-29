# frozen_string_literal: true

require 'spec_helper'

RSpec.describe FService::Base do
  describe '#Success' do
    subject(:response) { described_class.new.Success(:ok, data: 'yay!') }

    it { expect(response.types).to contain_exactly(:ok) }
    it { expect(response.value).to eq('yay!') }
  end

  describe '#Failure' do
    subject(:response) { described_class.new.Failure(:error, data: 'Whoops!') }

    it { expect(response.types).to contain_exactly(:error) }
    it { expect(response.error).to eq('Whoops!') }
  end

  describe '#Check' do
    context 'when block evaluates to true' do
      subject(:response) { described_class.new.Check(:math_works) { 1 < 2 } }

      it { expect(response).to be_successful }
      it { expect(response.types).to contain_exactly(:math_works) }
      it { expect(response.value!).to be_truthy }
    end

    context 'when block evaluates to false' do
      subject(:response) { described_class.new.Check(:math_works) { 1 > 2 } }

      it { expect(response).to be_failed }
      it { expect(response.types).to contain_exactly(:math_works) }
      it { expect(response.error).to be_falsy }
    end

    context 'when type is not specified' do
      subject(:response) { described_class.new.Check { 1 > 2 } }

      it { expect(response).to be_failed }
      it { expect(response.types).to be_empty }
      it { expect(response.error).to be_falsy }
    end

    context 'when data is passed' do
      subject(:response) { described_class.new.Check(data: 'that is an error') { 1 > 2 } }

      it { expect(response).to be_failed }
      it { expect(response.types).to be_empty }
      it { expect(response.error).to eq('that is an error') }
    end
  end

  describe '#Try' do
    subject(:response) { described_class.new.Try(:division) { 0 / 1 } }

    it { expect(response).to be_successful }
    it { expect(response.types).to contain_exactly(:division) }
    it { expect(response.value!).to be_zero }

    context 'when some exception is raised' do
      subject(:response) { described_class.new.Try(:division) { 1 / 0 } }

      it { expect(response).to be_failed }
      it { expect(response.types).to contain_exactly(:division) }
      it { expect(response.error).to be_a ZeroDivisionError }
    end

    context 'when type is not specified' do
      subject(:response) { described_class.new.Try { 0 / 1 } }

      it { expect(response).to be_successful }
      it { expect(response.types).to be_empty }
      it { expect(response.value!).to be_zero }
    end

    context 'when raised exception does not match specified exception' do
      subject(:response) { described_class.new.Try(catch: ZeroDivisionError) { 1 / '0' } }

      it { expect { response }.to raise_error TypeError }
    end
  end

  describe '.to_proc' do
    let(:double_number) do
      Class.new(described_class) do
        def initialize(number:)
          super()
          @number = number
        end

        def run
          Success(data: @number * 2)
        end
      end
    end

    it 'converts the class name to a proc' do
      values = [{ number: 1 }, { number: 2 }, { number: 3 }].map(&double_number).map(&:value!)

      expect(values).to eq([2, 4, 6])
    end
  end

  describe '.call' do
    context 'when the arguments do not match #initialize' do
      let(:strict_service) do
        Class.new(described_class) do
          def initialize(greeting:)
            super()
            @greeting = greeting
          end

          def run
            Success(:greeted, data: @greeting)
          end
        end
      end

      it { expect { strict_service.call }.to raise_error(ArgumentError, /missing keyword: :greeting/) }
    end

    context 'when the arguments match #initialize' do
      context 'but the subclass does not implement #run' do
        let(:unimplemented_service) { Class.new(described_class) }

        it 'raises NotImplementedError' do
          expect { unimplemented_service.call }.to raise_error(NotImplementedError, 'Services must implement #run')
        end
      end

      context 'and the subclass implements #run' do
        context 'but #run does not return a Result' do
          let(:invalid_return_service) do
            Class.new(described_class) do
              def run
                'This should be a Result'
              end
            end
          end

          it 'raises FService::Error' do
            expect { invalid_return_service.call }.to raise_error(FService::Error, 'Services must return a Result')
          end
        end

        context 'and #run returns a Result' do
          context 'and the service takes no arguments' do
            let(:parameterless_service) do
              Class.new(described_class) do
                def run
                  Success(:ok, data: 'This service is alright')
                end
              end
            end

            it { expect(parameterless_service.call).to have_succeed_with(:ok).and_value('This service is alright') }
          end

          context 'and the service takes positional arguments' do
            let(:positional_service) do
              Class.new(described_class) do
                def initialize(first_number, second_number)
                  super()
                  @first_number = first_number
                  @second_number = second_number
                end

                def run
                  Success(:summed, data: @first_number + @second_number)
                end
              end
            end

            it { expect(positional_service.call(2, 3)).to have_succeed_with(:summed).and_value(5) }
          end

          context 'and the service takes a positional hash' do
            let(:hash_service) do
              Class.new(described_class) do
                def initialize(attributes)
                  super()
                  @attributes = attributes
                end

                def run
                  Success(:echoed, data: @attributes)
                end
              end
            end

            it { expect(hash_service.call({ name: 'Ada' })).to have_succeed_with(:echoed).and_value({ name: 'Ada' }) }
          end

          context 'and the service takes keyword arguments' do
            let(:keyword_service) do
              Class.new(described_class) do
                def initialize(greeting:, recipient: 'World')
                  super()
                  @greeting = greeting
                  @recipient = recipient
                end

                def run
                  Success(:greeted, data: "#{@greeting}, #{@recipient}!")
                end
              end
            end

            context 'and optional keyword arguments are omitted' do
              it 'uses the initializer default' do
                expect(keyword_service.call(greeting: 'Hello'))
                  .to have_succeed_with(:greeted).and_value('Hello, World!')
              end

              it 'emits no deprecation warning' do
                expect { keyword_service.call(greeting: 'Hello') }.not_to output.to_stderr
              end
            end

            context 'and optional keyword arguments are provided' do
              it 'forwards the provided keyword value' do
                expect(keyword_service.call(greeting: 'Hi', recipient: 'Ada'))
                  .to have_succeed_with(:greeted).and_value('Hi, Ada!')
              end
            end
          end

          context 'and the service takes a block' do
            let(:block_service) do
              Class.new(described_class) do
                def initialize(&action)
                  super()
                  @action = action
                end

                def run
                  Success(:evaluated, data: @action.call)
                end
              end
            end

            it { expect(block_service.call { 'computed' }).to have_succeed_with(:evaluated).and_value('computed') }
          end

          context 'and the service takes mixed positional, keyword and block arguments' do
            let(:mixed_service) do
              Class.new(described_class) do
                def initialize(prefix, suffix:, &formatter)
                  super()
                  @prefix = prefix
                  @suffix = suffix
                  @formatter = formatter
                end

                def run
                  Success(:formatted, data: @formatter.call(@prefix, @suffix))
                end
              end
            end

            it 'forwards every argument kind to #initialize' do
              invocation = mixed_service.call('Hello', suffix: '!') { |prefix, suffix| "#{prefix} Ruby#{suffix}" }

              expect(invocation).to have_succeed_with(:formatted).and_value('Hello Ruby!')
            end
          end
        end
      end
    end
  end
end
