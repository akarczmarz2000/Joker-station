import { Button, LabeledList, NoticeBox, NumberInput, Section } from 'tgui-core/components';
import { useBackend } from '../../backend';
import { Window } from '../../layouts';

type Rate = 'mixing' | 'bypass' | 'delivery' | 'exhalation' | 'recovery' | 'waste';
type Data = Record<Rate, number> & { flush: boolean; pressure: number; delivered: number; collected: number; overflow: number };
const controls: { key: Rate; label: string; percent?: boolean }[] = [
  { key: 'mixing', label: 'Mixing rate' },
  { key: 'bypass', label: 'Bypass rate' },
  { key: 'delivery', label: 'Patient delivery', percent: true },
  { key: 'exhalation', label: 'Exhalation recovery', percent: true },
  { key: 'recovery', label: 'Cylinder recovery' },
  { key: 'waste', label: 'Waste exhaust' },
];
export const AnaesthetistMode = () => {
  const { act, data } = useBackend<Data>();
  return (
    <Window title="Anaesthetist Mode" width={480} height={480}>
      <Window.Content scrollable>
        {!!data.flush && <NoticeBox>Oxygen flush active. Rate settings locked.</NoticeBox>}
        <Section title="Advanced flow controls" buttons={<Button disabled={!!data.flush} onClick={() => act('reset')}>Restore defaults</Button>}>
          <LabeledList>
            {controls.map(({ key, label, percent }) => (
              <LabeledList.Item key={key} label={label}>
                <NumberInput value={data[key] ?? 0} minValue={0} maxValue={percent ? 100 : 5} step={percent ? 5 : 0.1} stepPixelSize={2} width="110px" unit={percent ? '%' : 'mol/cycle'} disabled={!!data.flush} onChange={(value) => act('rate', { key, value })} />
              </LabeledList.Item>
            ))}
          </LabeledList>
        </Section>
        <Section title="Live readings">
          <LabeledList>
            <LabeledList.Item label="Effective pressure">{(data.pressure ?? 0).toFixed(1)} kPa</LabeledList.Item>
            <LabeledList.Item label="Delivered last cycle">{(data.delivered ?? 0).toFixed(3)} mol</LabeledList.Item>
            <LabeledList.Item label="Exhalation collected (total)">{(data.collected ?? 0).toFixed(3)} mol</LabeledList.Item>
            <LabeledList.Item label="Exhalation overflow (total)">{(data.overflow ?? 0).toFixed(3)} mol</LabeledList.Item>
          </LabeledList>
        </Section>
      </Window.Content>
    </Window>
  );
};
