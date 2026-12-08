import { useState } from 'react';
import { Image, Pressable, StyleSheet, View } from 'react-native';
import type { ImagePickerAsset } from 'expo-image-picker';
import { useTheme } from '@/features/theme/ThemeProvider';

export type Mask = { x: number; y: number };
const maskWidth = .52;
const maskHeight = .075;

export function ProofPhoto({ photo, masks, onMask, onLoad, onError, label }: {
  photo: ImagePickerAsset; masks: Mask[]; label: string;
  onMask?: (mask: Mask) => void; onLoad?: () => void; onError?: () => void;
}) {
  const { colors } = useTheme();
  const [size, setSize] = useState({ width: 0, height: 0 });
  const aspectRatio = photo.width > 0 && photo.height > 0 ? photo.width / photo.height : 1;
  return <View style={{ width: '100%', maxWidth: 420, alignSelf: 'center', aspectRatio, borderRadius: 10, overflow: 'hidden', backgroundColor: colors.input }}
    onLayout={event => {
      const { width, height } = event.nativeEvent.layout;
      setSize({ width, height });
    }}>
    <Image source={{ uri: photo.uri }} accessibilityLabel={label} onLoad={onLoad} onError={onError}
      style={StyleSheet.absoluteFill} resizeMode="stretch" />
    <View pointerEvents="none" style={StyleSheet.absoluteFill}>
      {masks.map(({ x, y }, index) => <View key={index} testID="receipt-mask"
        style={{ position: 'absolute', backgroundColor: '#171A19', left: `${100 * x}%`, top: `${100 * y}%`, width: `${100 * maskWidth}%`, height: `${100 * maskHeight}%` }} />)}
    </View>
    {onMask && <Pressable accessibilityRole="button" accessibilityLabel="Zasłoń fragment zdjęcia paragonu"
      style={StyleSheet.absoluteFill} onPress={event => {
        if (!size.width || !size.height) return;
        const { locationX, locationY } = event.nativeEvent;
        const x = Number.isFinite(locationX) ? locationX / size.width : .5;
        const y = Number.isFinite(locationY) ? locationY / size.height : .5;
        onMask({
          x: Math.max(0, Math.min(1 - maskWidth, x - maskWidth / 2)),
          y: Math.max(0, Math.min(1 - maskHeight, y - maskHeight / 2)),
        });
      }} />}
  </View>;
}
