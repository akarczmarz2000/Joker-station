import {
  Box,
  Button,
  NumberInput,
  LabeledList,
  NoticeBox,
  Section,
  Stack,
} from 'tgui-core/components';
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
};

export const AnaestheticMachine = () => {
  const { act, data } = useBackend<Data>();
  const { cylinders = [], installedCount = 0, mixerOn, mixerStatus,
    reservoirPressure = 0, reservoirTarget = 200, composition = [] } = data;
  const totalWeight = cylinders.reduce((sum, cylinder) => sum + (cylinder.weight ?? 0), 0);

  return (
    <Window title="Anaesthetic Machine" width={1000} height={850}>
      <Window.Content scrollable>
        <Button icon="sliders" onClick={() => act('advanced')}>Anaesthetist Mode</Button>
        <Stack align="start">
          <Stack.Item basis="43%" grow={0} shrink={0}>
            <Section
              title="Gas Cylinders"
              buttons={
                <Box color="label">
                  {installedCount} / 4 installed
                </Box>
              }
            >
              {cylinders.map((cylinder) => (
                <Section
                  key={cylinder.slot}
                  title={`Cylinder ${cylinder.slot}`}
                  buttons={
                    <Button
                      icon="eject"
                      disabled={!cylinder.occupied}
                      onClick={() =>
                        act('eject', {
                          slot: cylinder.slot,
                        })
                      }
                    >
                      Eject
                    </Button>
                  }
                >
                  <LabeledList>
                    <LabeledList.Item label="Cylinder">
                      {cylinder.occupied ? (
                        cylinder.name
                      ) : (
                        <Box color="label">Empty slot</Box>
                      )}
                    </LabeledList.Item>

                    <LabeledList.Item label="Pressure">
                      {cylinder.occupied ? (
                        <Box
                          color={
                            cylinder.pressure > 0
                              ? 'good'
                              : 'bad'
                          }
                        >
                          {(cylinder.pressure ?? 0).toFixed(1)} kPa
                        </Box>
                      ) : (
                        '—'
                      )}
                    </LabeledList.Item>
                    {!!cylinder.occupied && (
                      <LabeledList.Item label="Contents">
                        {cylinder.composition?.length ? cylinder.composition.map((gas) => (
                          <Box key={gas.name}>{gas.name}: {gas.percent.toFixed(1)}%</Box>
                        )) : 'Empty'}
                      </LabeledList.Item>
                    )}
                    {!!cylinder.occupied && <LabeledList.Item label="Capacity">
                      {cylinder.fullness === undefined || cylinder.fullness === null ? 'Unknown nominal capacity' : `${cylinder.fullness.toFixed(1)}% full / ${cylinder.nominalPressure} kPa nominal`}
                      <Box color={cylinder.recoveryAvailable ? 'good' : 'label'}>{cylinder.recoveryAvailable ? `${cylinder.recoverySpace} mol recovery space` : 'Recovery unavailable'}</Box>
                    </LabeledList.Item>}
                    <LabeledList.Item label="Recovery filter">
                      {cylinder.recoveryGas || 'Unassigned'} — {(cylinder.recoveryPressure ?? 0).toFixed(1)} kPa
                      {cylinder.recoveryComposition?.map((gas) => (
                        <Box key={gas.name}>{gas.name}: {gas.moles.toFixed(3)} mol</Box>
                      ))}
                    </LabeledList.Item>
                    <LabeledList.Item label="Contribution">
                      {cylinder.occupied && !data.flushPending ? (
                        <NumberInput
                          animated
                          value={cylinder.weight ?? 0}
                          step={1}
                          unit="parts"
                          width="85px"
                          minValue={0}
                          maxValue={100}
                          stepPixelSize={2}
                          onChange={(value) =>
                            act(`node${cylinder.slot}`, {
                              concentration: value,
                            })
                          }
                        />
                      ) : (
                        <Box inline>{cylinder.weight ?? 0}</Box>
                      )}
                      <Box inline ml={1}>
                        {totalWeight ? (100 * (cylinder.weight ?? 0) / totalWeight).toFixed(1) : '0.0'}%
                      </Box>
                    </LabeledList.Item>
                  </LabeledList>
                </Section>
              ))}
            </Section>

            <NoticeBox>Insert a gas cylinder by clicking the machine while holding it.</NoticeBox>
          </Stack.Item>
          <Stack.Item grow={1} basis={0}>
            <Section title="Mixer" buttons={
              <Button disabled={!!data.flushPending} selected={!!mixerOn} onClick={() => act('toggle_mixer')}>
                {mixerOn ? 'Stop mixer' : 'Start mixer'}
              </Button>
            }>
              <LabeledList>
                <LabeledList.Item label="Status">{mixerStatus}</LabeledList.Item>
                <LabeledList.Item label="Chamber capacity">{data.chamberVolume ?? 20} L / {data.chamberLimit ?? 400} kPa</LabeledList.Item>
                <LabeledList.Item label="Operating target">{reservoirTarget} kPa</LabeledList.Item>
                <LabeledList.Item label="Reservoir pressure">
                  {(reservoirPressure ?? 0).toFixed(1)} / {reservoirTarget} kPa
                </LabeledList.Item>
                <LabeledList.Item label="Gas quantity">{(data.reservoirMoles ?? 0).toFixed(3)} mol</LabeledList.Item>
                <LabeledList.Item label="Temperature">{(data.reservoirTemperature ?? 0).toFixed(1)} K</LabeledList.Item>
                <LabeledList.Item label="Actual composition">
                  {composition?.length ? composition.map((gas) => (
                    <Box key={gas.name}>{gas.name}: {(gas.percent ?? 0).toFixed(1)}% ({(gas.moles ?? 0).toFixed(3)} mol)</Box>
                  )) : 'Empty'}
                </LabeledList.Item>
              </LabeledList>
            </Section>
            <Section title="Scrub and Recovery">
              <LabeledList>
                <LabeledList.Item label="Status">{data.scrubStatus}</LabeledList.Item>
                <LabeledList.Item label="Chamber capacity">{data.scrubVolume ?? 30} L / {data.chamberLimit ?? 400} kPa</LabeledList.Item>
                <LabeledList.Item label="Operating target">None — recovery only</LabeledList.Item>
                <LabeledList.Item label="Intake pressure">{(data.scrubPressure ?? 0).toFixed(1)} / {data.chamberLimit ?? 400} kPa</LabeledList.Item>
                <LabeledList.Item label="Bypass rate">{(data.bypassRate ?? 0).toFixed(2)} mol/cycle maximum</LabeledList.Item>
                <LabeledList.Item label="Intake contents">
                  {data.scrubComposition?.length ? data.scrubComposition.map((gas) => (
                    <Box key={gas.name}>{gas.name}: {gas.moles.toFixed(3)} mol</Box>
                  )) : 'Empty'}
                </LabeledList.Item>
              </LabeledList>
              <NoticeBox>Unmatched gases exhaust into the surrounding atmosphere.</NoticeBox>
            </Section>
            <Section title="Patient Delivery" buttons={
              <Button icon={data.tableConnected ? 'unlink' : 'link'}
                onClick={() => act(data.tableConnected ? 'disconnect_table' : 'connect_table')}>
                {data.tableConnected ? 'Disconnect table' : 'Connect adjacent table'}
              </Button>
            }>
              <LabeledList>
                <LabeledList.Item label="Operating table">
                  {data.tableConnected ? data.tableName : 'Not connected'}
                </LabeledList.Item>
                <LabeledList.Item label="Patient">
                  {data.patientName || 'None'} — {data.patientConnected ? 'Internals connected' : 'Internals disconnected'}
                </LabeledList.Item>
                <LabeledList.Item label="Airway">
                  {data.etTube ? 'ET tube inserted' : 'No ET tube'}
                  {!!data.etTube && <Button ml={1} onClick={() => act('remove_et_tube')}>Remove ET tube</Button>}
                </LabeledList.Item>
                <LabeledList.Item label="Exhaled gas collected">{(data.exhaledCollected ?? 0).toFixed(3)} mol total</LabeledList.Item>
                <LabeledList.Item label="Uncollected exhalation">{(data.exhaledOverflow ?? 0).toFixed(3)} mol total</LabeledList.Item>
                <LabeledList.Item label="Delivery pressure">
                  <NumberInput animated value={data.deliveryPressure ?? 101.3}
                    minValue={0} maxValue={data.deliveryMax ?? 200} step={1}
                    unit="kPa" width="85px"
                    onChange={(pressure) => act('delivery_pressure', { pressure })} />
                </LabeledList.Item>
                <LabeledList.Item label="Available pressure">
                  {(data.effectivePressure ?? 0).toFixed(1)} kPa
                </LabeledList.Item>
                <LabeledList.Item label="Delivered last cycle">
                  {(data.deliveredMoles ?? 0).toFixed(3)} mol
                </LabeledList.Item>
                <LabeledList.Item label="Valve">
                  <Button selected={!!data.deliveryOpen} disabled={!data.tableConnected || !!data.flushPending}
                    onClick={() => act('toggle_delivery')}>
                    {data.deliveryOpen ? 'Close delivery valve' : 'Open delivery valve'}
                  </Button>
                </LabeledList.Item>
              </LabeledList>
              <NoticeBox>Supply is drawn directly from the mixing chamber. Connect patient internals using the operating table.</NoticeBox>
            </Section>
            <Section title="Oxygen Flush">
              <LabeledList>
                <LabeledList.Item label="Status">{data.flushStatus || 'Standby'}</LabeledList.Item>
                <LabeledList.Item label="Emergency exhaust">{(data.emergencyExhaust ?? 0).toFixed(3)} mol total</LabeledList.Item>
                <LabeledList.Item label="Availability">
                  {data.flushBlockReason || 'Ready'}
                </LabeledList.Item>
              </LabeledList>
              <Button fluid icon="wind" color="good"
                disabled={!!data.flushPending || !!data.flushBlockReason}
                onClick={() => act('oxygen_flush')}>
                Oxygen Flush
              </Button>
              {!!data.flushPending && (
                <Button fluid color="bad" onClick={() => act('cancel_flush')}>
                  Cancel flush (leave delivery closed)
                </Button>
              )}
              <NoticeBox>Closes all inlets, empties the mixing chamber into the scrub chamber, then opens the oxygen inlet. Delivery is isolated until the requested pressure is available.</NoticeBox>
            </Section>
          </Stack.Item>
        </Stack>
      </Window.Content>
    </Window>
  );
};
