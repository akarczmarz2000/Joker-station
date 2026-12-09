import {
  Box,
  Button,
  NumberInput,
  LabeledList,
  Section,
  Stack,
} from 'tgui-core/components';
import { useState } from 'react';
import type { BooleanLike } from 'tgui-core/react';

import { useBackend } from '../../backend';
import { Window } from '../../layouts';

type Gas = { name: string; percent: number; moles: number };

type Cylinder = {
  slot: number;
  occupied: BooleanLike;
  name: string | null;
  pressure: number;
  weight: number;
  composition?: Gas[];
  fullness?: number;
  nominalPressure?: number;
  recoverySpace?: number;
  recoveryAvailable?: BooleanLike;
  recoveryGas?: string;
  recoveryPressure?: number;
  recoveryComposition?: Gas[];
};

type Data = {
  cylinders: Cylinder[];
  installedCount: number;
  mixerOn: BooleanLike;
  mixerStatus: string;
  reservoirPressure: number;
  reservoirTarget: number;
  composition: Gas[];
  reservoirMoles: number;
  reservoirTemperature: number;
  scrubPressure: number;
  scrubComposition: Gas[];
  scrubStatus: string;
  circulationRate: number;
  bypassRate: number;
  tableConnected: BooleanLike;
  tableName?: string;
  patientName?: string;
  patientConnected: BooleanLike;
  deliveryOpen: BooleanLike;
  deliveryPressure: number;
  deliveryMax: number;
  effectivePressure: number;
  deliveredMoles: number;
  chamberVolume: number;
  scrubVolume: number;
  etTube: BooleanLike;
  exhaledCollected: number;
  exhaledOverflow: number;
  emergencyExhaust: number;
  chamberLimit: number;
  flushPending: BooleanLike;
  flushStatus: string;
  flushBlockReason?: string;
  sample_valid?: BooleanLike;
  consciousness?: string;
  mac?: number;
  inspired_n2o?: number;
  inspired_o2?: number;
  expired_n2o?: number;
  expired_o2?: number;
  expired_co2?: number;
  respiratory_rate?: number;
};

const pressure = (value?: number) => value == null ? '-' : `${value.toFixed(1)} kPa`;
const quantity = (value?: number) => value == null ? '-' : `${value.toFixed(3)} mol`;
const mixture = (gases?: Gas[]) => gases?.length ? gases.map(g => `${g.name} ${g.percent.toFixed(1)}%`).join(' · ') : 'Empty';

export const AnaestheticMachine = () => {
  const { act, data } = useBackend<Data>();
  const [details, setDetails] = useState(false);
  const [expanded, setExpanded] = useState<number | null>(null);
  const cylinders = data.cylinders ?? [];
  const totalWeight = cylinders.reduce((sum, c) => sum + (c.weight ?? 0), 0);
  const valid = !!data.patientConnected && !!data.sample_valid;
  return (
    <Window title="Anaesthetic Machine" width={900} height={720}>
      <Window.Content scrollable>
        <Section title="Patient monitor" buttons={<Button icon="sliders" onClick={() => act('advanced')}>Anaesthetist Mode</Button>}>
          <Stack align="center">
            <Stack.Item grow={1}><Box color="label">MAC</Box><Box fontSize="28px" bold>{valid ? data.mac?.toFixed(2) ?? '-' : '-'}</Box></Stack.Item>
            <Stack.Item grow={1}><Box color="label">Patient</Box><Box bold>{data.patientName || 'None'}</Box><Box>{data.patientConnected ? data.consciousness || '-' : 'Not connected'}</Box></Stack.Item>
            <Stack.Item grow={1}><Box color="label">Respiratory rate</Box><Box bold>{valid && data.respiratory_rate != null ? `${data.respiratory_rate.toFixed(1)} /min` : '-'}</Box></Stack.Item>
          </Stack>
          <Stack mt={1}>
            <Stack.Item grow={1}><Box color="label">Inspired N₂O / O₂</Box>{valid ? `${pressure(data.inspired_n2o)} / ${pressure(data.inspired_o2)}` : '-'}</Stack.Item>
            <Stack.Item grow={1}><Box color="label">Expired N₂O / O₂ / CO₂</Box>{valid ? `${pressure(data.expired_n2o)} / ${pressure(data.expired_o2)} / ${pressure(data.expired_co2)}` : '-'}</Stack.Item>
          </Stack>
          {!!data.patientConnected && !valid && <Box color="label">Awaiting breath measurement.</Box>}
        </Section>
        <Stack align="start">
          <Stack.Item grow={1} basis={0}>
            <Section title={`Gas cylinders (${data.installedCount ?? 0}/4)`}>
              {cylinders.map(c => (
                <Section key={c.slot} title={`${c.slot}. ${c.occupied ? c.name : 'Empty'}`} buttons={<><Button icon="info" selected={expanded === c.slot} onClick={() => setExpanded(expanded === c.slot ? null : c.slot)} /><Button icon="eject" disabled={!c.occupied} onClick={() => act('eject', { slot: c.slot })}>Eject</Button></>}>
                  {!!c.occupied && <>
                    <Stack align="center"><Stack.Item grow={1}>{pressure(c.pressure)}</Stack.Item><Stack.Item><NumberInput animated value={c.weight ?? 0} step={1} unit="parts" width="80px" minValue={0} maxValue={100} stepPixelSize={2} disabled={!!data.flushPending} onChange={value => act(`node${c.slot}`, { concentration: value })} /></Stack.Item><Stack.Item>{totalWeight ? (100 * (c.weight ?? 0) / totalWeight).toFixed(1) : '0.0'}%</Stack.Item></Stack>
                    <Box color="label">{mixture(c.composition)}</Box>
                  </>}
                  {expanded === c.slot && <LabeledList>
                    <LabeledList.Item label="Fill">{c.fullness == null ? 'Unknown' : `${c.fullness.toFixed(1)}% / ${pressure(c.nominalPressure)} rated`}</LabeledList.Item>
                    <LabeledList.Item label="Recovery capacity">{c.recoveryAvailable ? quantity(c.recoverySpace) : 'Unavailable'}</LabeledList.Item>
                    <LabeledList.Item label="Recovery filter">{c.recoveryGas || 'Unassigned'} · {pressure(c.recoveryPressure)}</LabeledList.Item>
                    <LabeledList.Item label="Recovered gas">{c.recoveryComposition?.map(g => `${g.name}: ${quantity(g.moles)}`).join(' · ') || 'Empty'}</LabeledList.Item>
                  </LabeledList>}
                </Section>
              ))}
            </Section>
            <Section title="Mixing chamber" buttons={<Button disabled={!!data.flushPending} selected={!!data.mixerOn} onClick={() => act('toggle_mixer')}>{data.mixerOn ? 'Stop mixer' : 'Start mixer'}</Button>}>
              <Box>{data.mixerStatus} · {pressure(data.reservoirPressure)} / {pressure(data.reservoirTarget)}</Box>
              <Box>{mixture(data.composition)}</Box>
            </Section>
          </Stack.Item>
          <Stack.Item grow={1} basis={0}>
            <Section title="Patient delivery" buttons={<Button icon={data.tableConnected ? 'unlink' : 'link'} onClick={() => act(data.tableConnected ? 'disconnect_table' : 'connect_table')}>{data.tableConnected ? 'Disconnect table' : 'Connect table'}</Button>}>
              <LabeledList>
                <LabeledList.Item label="Table">{data.tableConnected ? data.tableName : 'Not connected'}</LabeledList.Item>
                <LabeledList.Item label="Breathing circuit">{data.patientConnected ? 'Connected' : 'Disconnected'}</LabeledList.Item>
                <LabeledList.Item label="Airway">{data.etTube ? 'ET tube inserted' : 'No ET tube'} {!!data.etTube && <Button onClick={() => act('remove_et_tube')}>Remove</Button>}</LabeledList.Item>
                <LabeledList.Item label="Set pressure"><NumberInput animated value={data.deliveryPressure ?? 101.3} minValue={0} maxValue={data.deliveryMax ?? 200} step={1} unit="kPa" width="90px" onChange={pressure => act('delivery_pressure', { pressure })} /></LabeledList.Item>
                <LabeledList.Item label="Available pressure">{pressure(data.effectivePressure)}</LabeledList.Item>
              </LabeledList>
              <Button fluid selected={!!data.deliveryOpen} disabled={!data.tableConnected || !!data.flushPending} onClick={() => act('toggle_delivery')}>{data.deliveryOpen ? 'Close delivery valve' : 'Open delivery valve'}</Button>
            </Section>
            <Section title="Oxygen flush">
              <Box>{data.flushStatus || 'Standby'}</Box>
              {!!data.flushBlockReason && <Box color="label">{data.flushBlockReason}</Box>}
              <Button fluid icon="wind" color="good" disabled={!!data.flushPending || !!data.flushBlockReason} onClick={() => act('oxygen_flush')}>Oxygen flush</Button>
              {!!data.flushPending && <Button fluid color="bad" onClick={() => act('cancel_flush')}>Cancel flush (delivery closed)</Button>}
            </Section>
            <Section title="Gas recovery"><Box>{data.scrubStatus} · {pressure(data.scrubPressure)}</Box><Box color="label">{mixture(data.scrubComposition)}</Box></Section>
          </Stack.Item>
        </Stack>
        <Section title="Circuit details" buttons={<Button icon={details ? 'chevron-up' : 'chevron-down'} onClick={() => setDetails(!details)}>{details ? 'Hide' : 'Show'}</Button>}>
          {details && <LabeledList>
            <LabeledList.Item label="Mixing chamber">{data.chamberVolume ?? 20} L / {pressure(data.chamberLimit ?? 400)} · {quantity(data.reservoirMoles)} · {data.reservoirTemperature?.toFixed(1) ?? '-'} K</LabeledList.Item>
            <LabeledList.Item label="Mixture quantities">{data.composition?.map(g => `${g.name}: ${quantity(g.moles)}`).join(' · ') || 'Empty'}</LabeledList.Item>
            <LabeledList.Item label="Recovery chamber">{data.scrubVolume ?? 30} L / {pressure(data.chamberLimit ?? 400)}</LabeledList.Item>
            <LabeledList.Item label="Recovery contents">{data.scrubComposition?.map(g => `${g.name}: ${quantity(g.moles)}`).join(' · ') || 'Empty'}</LabeledList.Item>
            <LabeledList.Item label="Bypass limit">{data.bypassRate?.toFixed(2) ?? '-'} mol/cycle</LabeledList.Item>
            <LabeledList.Item label="Recent gas delivery">{quantity(data.deliveredMoles)}</LabeledList.Item>
            <LabeledList.Item label="Exhalation recovered">{quantity(data.exhaledCollected)}</LabeledList.Item>
            <LabeledList.Item label="Exhalation vented">{quantity(data.exhaledOverflow)}</LabeledList.Item>
            <LabeledList.Item label="Emergency exhaust">{quantity(data.emergencyExhaust)}</LabeledList.Item>
          </LabeledList>}
        </Section>
      </Window.Content>
    </Window>
  );
};
