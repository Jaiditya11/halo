import { Composition } from "remotion";
import { HaloPromo, DURATION } from "./HaloPromo";

export const Root: React.FC = () => (
  <Composition id="HaloPromo" component={HaloPromo} durationInFrames={DURATION} fps={30} width={1920} height={1080} />
);
