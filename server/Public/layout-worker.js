// Háttérszál a szerkesztő hosszú számolásaihoz (docs/kliens-vezetes-circuit-plan.md 2.): a vonalak vezetése és a dobozok
// rendezése itt fut, hogy a kezelőfelület ne álljon meg. Üzenet: {id, kind: "route" | "arrange", request (JSON szöveg)};
// válasz menet közben {id, progress: [kész, összes]}, a végén {id, result} vagy {id, error}. Megszakítás: a szerkesztő
// leállítja a szálat (terminate), és újat indít.
import {layoutTask} from "./layout-task.js?v=15";

self.onmessage = ({data}) => {
  const {id, kind, request} = data;
  let last = 0;
  // A haladás legfeljebb tizedmásodpercenként megy át (és a végén).
  const progress = (done, total) => {
    const now = performance.now();
    if (done < total && now - last < 100) return;
    last = now;
    self.postMessage({id, progress: [done, total]});
  };
  try { self.postMessage({id, result: layoutTask(kind, JSON.parse(request), {progress})}); }
  catch (error) { self.postMessage({id, error: String(error?.message ?? error)}); }
};
