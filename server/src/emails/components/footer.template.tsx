import * as React from 'react';
import { Link, Text } from 'react-email';

export const ImmichFooter = () => (
  <Text className="text-center text-sm text-immich-footer">
    iMemory is based on <Link href="https://immich.app">Immich</Link>, available under the GNU AGPL v3 license.
  </Text>
);
