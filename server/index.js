import 'dotenv/config';
import { readFileSync } from 'node:fs';
import express from 'express';
import cors from 'cors';
import rateLimit from 'express-rate-limit';
import { initializeApp, getApps, cert } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore } from 'firebase-admin/firestore';
import { AccessToken } from 'livekit-server-sdk';

const app = express();

app.use(cors());
app.use(express.json({ limit: '10kb' }));

app.use('/token', rateLimit({
  windowMs: 15 * 60 * 1000,
  limit: 20,
  standardHeaders: 'draft-7',
  legacyHeaders: false,
}));

function initFirebase() {
  if (getApps().length) return;

  const file = process.env.FIREBASE_SERVICE_ACCOUNT_FILE ||
    './firebase-service-account.json';
  const account = JSON.parse(readFileSync(file, 'utf8'));

  if (account.project_id !== 'ktg-truth-or-dare') {
    throw new Error('Firebase project mismatch');
  }

  initializeApp({ credential: cert(account) });
}

app.get('/health', (_req, res) => {
  res.json({ ok: true, service: 'KTG voice token service' });
});

app.post('/token', async (req, res) => {
  try {
    const authHeader = req.headers.authorization || '';

    if (!authHeader.startsWith('Bearer ')) {
      return res.status(401).json({ error: 'Firebase login required' });
    }

    const { roomCode } = req.body ?? {};

    if (typeof roomCode !== 'string' ||
        !/^KTG[A-Z0-9]{5}$/.test(roomCode)) {
      return res.status(400).json({ error: 'Invalid room code' });
    }

    if (!process.env.LIVEKIT_URL ||
        !process.env.LIVEKIT_API_KEY ||
        !process.env.LIVEKIT_API_SECRET) {
      return res.status(503).json({ error: 'Voice service not configured' });
    }

    initFirebase();

    const decoded = await getAuth().verifyIdToken(
      authHeader.slice(7)
    );

    const uid = decoded.uid;
    const db = getFirestore();
    const roomRef = db.collection('rooms').doc(roomCode);

    const [roomSnap, playerSnap] = await Promise.all([
      roomRef.get(),
      roomRef.collection('players').doc(uid).get(),
    ]);

    if (!roomSnap.exists || !playerSnap.exists) {
      return res.status(403).json({
        error: 'You are not a member of this room',
      });
    }

    if (roomSnap.data()?.status === 'closed') {
      return res.status(403).json({ error: 'Room is closed' });
    }

    const token = new AccessToken(
      process.env.LIVEKIT_API_KEY,
      process.env.LIVEKIT_API_SECRET,
      { identity: uid, ttl: '1h' }
    );

    token.addGrant({
      roomJoin: true,
      room: `ktg-${roomCode}`,
      canPublish: true,
      canSubscribe: true,
    });

    res.json({
      serverUrl: process.env.LIVEKIT_URL,
      token: await token.toJwt(),
    });
  } catch (error) {
    console.error('Voice token error:', error.message);
    res.status(500).json({
      error: 'Could not authorize voice connection',
    });
  }
});

const port = Number(process.env.PORT || 3000);
app.listen(port, '0.0.0.0', () => {
  console.log(`KTG token server listening on ${port}`);
});
