import { createContext, useContext, useEffect, useRef, useState, type Dispatch, type PropsWithChildren } from 'react';
import { Platform } from 'react-native';
import { useAuth } from '@/features/auth';
import { useSessionKey } from '@/features/catalog/hooks';
import { initialReview, updateReview, type ReviewState } from './reviewDemo';

const ReviewDemoContext = createContext<{
  state: ReviewState; dispatch: Dispatch<Parameters<typeof updateReview>[1]>;
} | null>(null);

type Snapshot = { session: string | null; state: ReviewState; revision: number; local: boolean };
type DemoMessage = { type: 'request' } | { type: 'snapshot'; state: ReviewState; revision: number };
const initialSnapshot = (session: string | null): Snapshot => ({ session, state: initialReview, revision: 0, local: false });

export function ReviewDemoProvider({ children }: PropsWithChildren) {
  const session = useSessionKey();
  const { state: auth } = useAuth();
  const owner = auth.status === 'signedIn' ? auth.user.id : null;
  const [demo, setDemo] = useState(() => initialSnapshot(session));
  const latest = useRef(demo);
  const channel = useRef<BroadcastChannel | null>(null);
  if (demo.session !== session) setDemo(initialSnapshot(session));
  const state = demo.session === session ? demo.state : initialReview;

  // The standalone demo and the shopping app share temporary state in open browser tabs.
  useEffect(() => {
    if (Platform.OS !== 'web' || !owner || !session || typeof BroadcastChannel === 'undefined') return;
    const connection = new BroadcastChannel(`smartcart-price-review-demo:${owner}`);
    channel.current = connection;
    connection.onmessage = ({ data }: MessageEvent<DemoMessage>) => {
      if (data.type === 'request') {
        const snapshot = latest.current;
        if (snapshot.session === session && snapshot.revision > 0) {
          connection.postMessage({ type: 'snapshot', state: snapshot.state, revision: snapshot.revision });
        }
      } else if (data.type === 'snapshot') {
        setDemo(previous => previous.session === session && data.revision > previous.revision
          ? { session, state: data.state, revision: data.revision, local: false } : previous);
      }
    };
    connection.postMessage({ type: 'request' });
    return () => { channel.current = null; connection.close(); };
  }, [owner, session]);

  useEffect(() => {
    latest.current = demo;
    if (demo.local && demo.session === session) {
      channel.current?.postMessage({ type: 'snapshot', state: demo.state, revision: demo.revision });
    }
  }, [demo, session]);

  const dispatch: Dispatch<Parameters<typeof updateReview>[1]> = action => {
    const timestamp = Date.now();
    setDemo(previous => {
      if (session === null || previous.session !== session) return previous;
      const state = updateReview(previous.state, action);
      return state === previous.state ? previous : { session, state, revision: Math.max(timestamp, previous.revision + 1), local: true };
    });
  };
  return <ReviewDemoContext.Provider value={{ state, dispatch }}>{children}</ReviewDemoContext.Provider>;
}

export function useReviewDemo() {
  const demo = useContext(ReviewDemoContext);
  if (!demo) throw new Error('Brak kontekstu makiety zgłoszeń.');
  return demo;
}
